#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "search/results/search_results.sats"

(* SEARCH_RESULT_FILE_HEADER is ~1: all four bytes of the match word are 255,
   whatever the byte order. buf_byte_is is false outside the length, so a row
   past the table is not a header and no offset is trusted. *)
macdef WORD_BYTE_ALL_ONES = 255

(* The proven negation of the literal: a plain ~1 compiles to a checked operation. *)
macdef NO_ROW = arith_neg(1)

(* A row of a table of n rows fits a size: 16 bytes per row, 16 * n <= SZ_MAX. *)
stadef ROW_BYTES = 16

fn word_is_all_ones{a:nat | a + 4 <= SZ_MAX}(meta: !Buf, at: int(a)):<1> bool =
    buf_byte_is(meta, at, WORD_BYTE_ALL_ONES)
        andalso buf_byte_is(meta, at + 1, WORD_BYTE_ALL_ONES)
        andalso buf_byte_is(meta, at + 2, WORD_BYTE_ALL_ONES)
        andalso buf_byte_is(meta, at + 3, WORD_BYTE_ALL_ONES)

(* Rows in the table: its byte length is a size, so the count is a natural whose rows fit it. *)
fn row_count(meta: !Buf):<1> [n:nat | ROW_BYTES * n <= SZ_MAX] int(n) =
    buf_len(meta) / (SEARCH_RESULT_WORDS * WORD32_BYTES)

(* The one gate of the row tables: a caller's int parsed against the row count n. The result
   is the row itself when 0 <= row < n and the typed sentinel ~1 otherwise, so a reader below
   it holds a proven row and tests nothing more. *)
fn row_ix{n:nat}(n: int(n), row: int):<> [k:int | ~1 <= k; k < n] int(k) = let
    val r = int_of_llint(llint_of_any_int(row))
in
    if r < 0 then
        NO_ROW
    else if r < n then
        r
    else
        NO_ROW
end

(* The match word of row r is all ones: the row is a file header. *)
fn header_at{r:nat | ROW_BYTES * r + ROW_BYTES <= SZ_MAX}(meta: !Buf, row: int(r)):<1> bool =
    word_is_all_ones(meta, (row * SEARCH_RESULT_WORDS + SEARCH_RESULT_MATCH) * WORD32_BYTES)

implement search_row_is_header(meta, row) = let
    val k = row_ix(row_count(meta), row)
in
    if k >= 0 then header_at(meta, k) else false
end

(* Whether the rows below a header are shown: a collapsed header hides them until the next
   header. *)
datatype GroupState =
    | GroupShown of ()
    | GroupHidden of ()

fn group_state{r:int}(collapsed: !Buf, row: int(r)):<1> GroupState =
    if buf_byte_is(collapsed, row, 1) then
        GroupHidden()
    else
        GroupShown()

(* The rows left are the metric; a header hides its children when its flag byte is 1. *)
fun count_walk{r:nat}{n,i,v:nat | i + n <= r; v <= i; ROW_BYTES * r <= SZ_MAX} .<n>. (
    left: int(n),
    meta: !Buf,
    collapsed: !Buf,
    i: int(i),
    visible: int(v),
    state: GroupState
):<1> [x:nat | v <= x; x <= v + n] int(x) =
    if left = 0 then
        visible
    else if header_at(meta, i) then
        count_walk{r}(left - 1, meta, collapsed, i + 1, visible + 1, group_state(collapsed, i))
    else
        case+ state of
        | GroupHidden() => count_walk{r}(left - 1, meta, collapsed, i + 1, visible, state)
        | GroupShown() => count_walk{r}(left - 1, meta, collapsed, i + 1, visible + 1, state)

fun find_walk{r:nat}{n,i,v:nat | i + n <= r; v <= i; ROW_BYTES * r <= SZ_MAX} .<n>. (
    left: int(n),
    meta: !Buf,
    collapsed: !Buf,
    target: int,
    i: int(i),
    visible: int(v),
    state: GroupState
):<1> [x:int | ~1 <= x; x < r] int(x) =
    if left = 0 then
        NO_ROW
    else if header_at(meta, i) then (
        if ieq(visible, target) then
            i
        else
            find_walk{r}(
                left - 1,
                meta,
                collapsed,
                target,
                i + 1,
                visible + 1,
                group_state(collapsed, i)
            )
    ) else
        case+ state of
        | GroupHidden() => find_walk{r}(left - 1, meta, collapsed, target, i + 1, visible, state)
        | GroupShown() =>
            if ieq(visible, target) then
                i
            else
                find_walk{r}(left - 1, meta, collapsed, target, i + 1, visible + 1, state)

implement search_visible_count(meta, collapsed) = let
    val [n:int] rows = row_count(meta)
in
    count_walk{n}(rows, meta, collapsed, 0, 0, GroupShown())
end

implement search_source_row(meta, collapsed, visible) =
    if visible < 0 then
        NO_ROW
    else let
        val [n:int] rows = row_count(meta)
    in
        find_walk{n}(rows, meta, collapsed, visible, 0, 0, GroupShown())
    end

fn set_len_max{n,a,b:nat | a <= n; b <= n}(buf: !BufN(n), a: int(a), b: int(b)):<!wrt> void =
    if a > b then
        bufn_set_len(buf, a)
    else
        bufn_set_len(buf, b)

(* The flag byte of row r is read and flipped after the flag table grew to
   r + 1 bytes (bufn_reserve proves r < capacity). *)
fn toggle_row{r:nat | r < SZ_MAX}(collapsed: &Buf >> _, row: int(r)):<1> void = let
    val () = buf_index_var(collapsed)
    val length = bufn_len(collapsed)
    val () = bufn_reserve(collapsed, row + 1)
    val flag = bufn_get(collapsed, row)
    val () = bufn_set(collapsed, row, if flag = 1 then 0 else 1)
    val () = set_len_max(collapsed, length, row + 1)
in
    buf_unindex_var(collapsed)
end

implement search_toggle_group(meta, collapsed, row) = let
    val k = row_ix(row_count(meta), row)
in
    if k < 0 then
        false
    else if not(header_at(meta, k)) then
        false
    else let
        val () = toggle_row(collapsed, k)
    in
        true
    end
end

(* The row after row + step, wrapping: past the last row to 0, before the first to the last. *)
fn wrap_row{r,rows,s:int | 0 <= r; r < rows; ROW_BYTES * rows <= SZ_MAX; s == 1 || s == ~1}(
    row: int(r),
    step: int(s),
    count: int(rows)
):<> [k:int | 0 <= k; k < rows] int(k) =
    if row + step < 0 then
        count - 1
    else if row + step >= count then
        0
    else
        row + step

(* Walks from row, wrapping at both ends, to the first row that is not a header; the rows left
   are the metric (a table of headers only has no result). A step is 1 or ~1. *)
fun next_result
    {r,n,rows,s:int | 0 <= r; r < rows; 0 <= n; ROW_BYTES * rows <= SZ_MAX; s == 1 || s == ~1}
    .<n>.
(
    left: int(n),
    meta: !Buf,
    row: int(r),
    step: int(s),
    count: int(rows)
):<1> [k:int | ~1 <= k; k < rows] int(k) =
    if left = 0 then
        NO_ROW
    else if header_at(meta, row) then
        next_result(left - 1, meta, wrap_row(row, step, count), step, count)
    else
        row

(* The first candidate for a current row: current + step, read as a row; the sum is not formed
   (current is any int) but compared as current < ~step, current >= count - step. *)
fn first_row{rows,s:int | 0 < rows; ROW_BYTES * rows <= SZ_MAX; s == 1 || s == ~1}(
    count: int(rows),
    current: int,
    step: int(s)
):<> [k:int | 0 <= k; k < rows] int(k) = let
    val c = int_of_llint(llint_of_any_int(current))
in
    if c < ~step then
        count - 1
    else if c >= count - step then
        0
    else
        c + step
end

implement search_next_result(meta, current, direction) = let
    val rows = row_count(meta)
    val step = (if direction < 0 then ~1 else 1): [s:int | s == 1 || s == ~1] int(s)
in
    if rows = 0 then
        NO_ROW
    else
        next_result(rows, meta, first_row(rows, current, step), step, rows)
end
