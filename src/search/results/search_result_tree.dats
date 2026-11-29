#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "search/results/search_results.sats"

(* SEARCH_RESULT_FILE_HEADER is ~1: all four bytes of the match word are 255,
   whatever the byte order. buf_byte_is is false outside the length, so a row
   past the table is not a header and no offset is trusted. *)
macdef WORD_BYTE_ALL_ONES = 255

fun word_is_all_ones(meta: !Buf, at: int): bool =
    buf_byte_is(meta, at, WORD_BYTE_ALL_ONES)
        andalso buf_byte_is(meta, iadd(at, 1), WORD_BYTE_ALL_ONES)
        andalso buf_byte_is(meta, iadd(at, 2), WORD_BYTE_ALL_ONES)
        andalso buf_byte_is(meta, iadd(at, 3), WORD_BYTE_ALL_ONES)

implement search_row_is_header(meta, row) =
    ige(row, 0)
        andalso ilt(row, idiv(buf_len(meta), imul(SEARCH_RESULT_WORDS, WORD32_BYTES)))
        andalso word_is_all_ones(
            meta,
            imul(iadd(imul(row, SEARCH_RESULT_WORDS), SEARCH_RESULT_MATCH), WORD32_BYTES)
        )

(* Rows in the table: the byte length is never negative; the logged fallback
   answers "no rows" if it ever were. *)
fun row_count(meta: !Buf): [n:nat] int(n) = let
    val n = airlock_int(idiv(buf_len(meta), imul(SEARCH_RESULT_WORDS, WORD32_BYTES)))
in
    if n >= 0 then
        n
    else let
        val () =
            println!("event=search_results status=rejected reason=negative_row_count value=", n)
    in
        0
    end
end

fun bump{v:nat}(v: int(v), skip: bool): [r:nat | v <= r; r <= v + 1] int(r) =
    if skip then v else v + 1

(* The rows left are the metric; a header hides its children when its flag byte is 1. *)
fun count_walk{n,v:nat} .<n>. (
    left: int(n),
    meta: !Buf,
    collapsed: !Buf,
    i: int,
    visible: int(v),
    hidden: bool
): [r:nat | v <= r] int(r) =
    if left = 0 then
        visible
    else let
        val header = search_row_is_header(meta, i)
        val skip: bool = if header then false else hidden
        val hide_children =
            if header then
                buf_byte_is(collapsed, i, 1)
            else
                hidden
    in
        count_walk(left - 1, meta, collapsed, iadd(i, 1), bump(visible, skip), hide_children)
    end

fun find_walk{n,i:nat} .<n>. (
    left: int(n),
    meta: !Buf,
    collapsed: !Buf,
    target: int,
    i: int(i),
    visible: int,
    hidden: bool
): [r:int | r >= ~1] int(r) =
    if left = 0 then
        ~1
    else let
        val header = search_row_is_header(meta, i)
        val skip: bool = if header then false else hidden
        val hide_children =
            if header then
                buf_byte_is(collapsed, i, 1)
            else
                hidden
        val selected: bool = if skip then false else ieq(visible, target)
    in
        if selected then
            i
        else
            find_walk(
                left - 1,
                meta,
                collapsed,
                target,
                i + 1,
                iadd(visible, if skip then 0 else 1),
                hide_children
            )
    end

implement search_visible_count(meta, collapsed) =
    count_walk(row_count(meta), meta, collapsed, 0, 0, false)

implement search_source_row(meta, collapsed, visible) =
    if ilt(visible, 0) then
        ~1
    else
        find_walk(row_count(meta), meta, collapsed, visible, 0, 0, false)

fun set_len_max{n,a,b:nat | a <= n; b <= n}(buf: !BufN(n), a: int(a), b: int(b)): void =
    if a > b then
        bufn_set_len(buf, a)
    else
        bufn_set_len(buf, b)

(* The flag byte of row r is read and flipped after the flag table grew to
   r + 1 bytes (bufn_reserve proves r < capacity). *)
implement search_toggle_group(meta, collapsed, row) = let
    val r = airlock_int(row)
in
    if r < 0 then
        false
    else if not(search_row_is_header(meta, row)) then
        false
    else let
        val () = buf_index_var(collapsed)
        val length = bufn_len(collapsed)
        val () = bufn_reserve(collapsed, r + 1)
        val flag = bufn_get(collapsed, r)
        val () = bufn_set(collapsed, r, if ieq(flag, 1) then 0 else 1)
        val () = set_len_max(collapsed, length, r + 1)
        val () = buf_unindex_var(collapsed)
    in
        true
    end
end

fun next_result{n:nat} .<n>. (
    left: int(n),
    meta: !Buf,
    row: int,
    direction: int,
    count: int
): [r:int | r >= ~1] int(r) =
    if left = 0 then
        ~1
    else let
        val candidate =
            if ilt(row, 0) then
                isub(count, 1)
            else if ige(row, count) then
                0
            else
                row
    in
        if search_row_is_header(meta, candidate) then
            next_result(left - 1, meta, iadd(candidate, direction), direction, count)
        else let
            val c = airlock_int(candidate)
        in
            if c >= 0 then c else ~1
        end
    end

implement search_next_result(meta, current, direction) = let
    val rows = row_count(meta)
    val step = if ilt(direction, 0) then ~1 else 1
in
    next_result(rows, meta, iadd(current, step), step, rows)
end
