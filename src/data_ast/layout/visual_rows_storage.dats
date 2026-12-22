#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
#include "data_ast/layout/layout_gate.hats"

(* The first value past the sizes (Sz), past the row extents (PxSumNat). *)
macdef SIZE_BOUND = 1073741824
macdef ROW_EXTENT_BOUND = 134217729
(* The first value past the widths (ROW_WIDTH_MAX). *)
macdef ROW_WIDTH_BOUND = 33554433
(* The first value past the lines (DocLine), past the font sizes (ROW_PX_MAX). *)
macdef LINE_BOUND = 268435455
macdef ROW_PX_BOUND = 97

implement visual_rows_dispose(rows) = let
    val+ ~VisualRows(text, map, lines, data, n, key, plans) = rows
    val () = visual_plans_dispose(plans)
    val () = buf_free(text)
    val () = buf_free(map)
    val () = buf_free(lines)
in
    bufn_free(data)
end

fn projection(a: VisualProjection, b: VisualProjection):<> bool =
    case+ a of
    | VisualSource() => (
            case+ b of
            | VisualSource() => true
            | VisualRendered() => false
        )
    | VisualRendered() =>
        case+ b of
        | VisualSource() => false
        | VisualRendered() => true

(* Faces load lazily while shaping. Rows built while a face was not loaded yet
   never needed it (shaping would have loaded it), so a later load of that face
   keeps them valid; any other face change does not. *)
fn same_face(font: int, generation: int, current: int, current_generation: int):<1> bool =
    ilt(font, 0) orelse (ieq(font, current) andalso ieq(generation, current_generation))

(* The view range moves with every edit (its end is the text length when unbounded); it only
   decides per line whether the line is shaped, which the carried line's target records. *)
implement visual_key_carry_matches(a, k) =
    ieq(a.width, k.width)
        andalso ieq(a.px, k.px)
        andalso ieq(a.height, k.height)
        andalso ieq(a.ascent, k.ascent)
        andalso same_face(a.primary, a.primaryGeneration, k.primary, k.primaryGeneration)
        andalso same_face(a.fallback, a.fallbackGeneration, k.fallback, k.fallbackGeneration)
        andalso same_face(a.symbol, a.symbolGeneration, k.symbol, k.symbolGeneration)
        andalso same_face(a.emoji, a.emojiGeneration, k.emoji, k.emojiGeneration)
        andalso projection(a.projection, k.projection)

implement visual_key_context_matches(a, k) =
    ieq(a.width, k.width)
        andalso ieq(a.px, k.px)
        andalso ieq(a.sourceStart, k.sourceStart)
        andalso ieq(a.sourceFinish, k.sourceFinish)
        andalso ieq(a.rawStart, k.rawStart)
        andalso ieq(a.rawFinish, k.rawFinish)
        andalso ieq(a.height, k.height)
        andalso ieq(a.ascent, k.ascent)
        andalso same_face(a.primary, a.primaryGeneration, k.primary, k.primaryGeneration)
        andalso same_face(a.fallback, a.fallbackGeneration, k.fallback, k.fallbackGeneration)
        andalso same_face(a.symbol, a.symbolGeneration, k.symbol, k.symbolGeneration)
        andalso same_face(a.emoji, a.emojiGeneration, k.emoji, k.emojiGeneration)
        andalso projection(a.projection, k.projection)

implement visual_rows_matches(rows, k) = let
    val+ VisualRows(t, m, l, d, n, a, plans) = rows
in
    ieq(a.version, k.version) andalso visual_key_context_matches(a, k)
end

(* The text, map and line tables of VisualRows are plain owners shared with the wrap/paint
   modules, so each accessor opens a local BufN view of the ones it touches
   (val+ @VisualRows unfolds the fields as variables; buf_index_var /
   buf_unindex_var switch them in place); the row data is indexed by its capacity, which holds
   the n records (40 * n <= c). Row records (VISUAL_ROW_WORDS words)
   are parsed once per record: the row index against the row count, the word
   indices inside a record are then proven from that single parse. *)
fn row_word{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}{f:nat | f < 10}(
    d: !BufN(c),
    b: int(b),
    f: int(f)
):<> int = bufn_get32(d, b + f)

(* The row that stands for no row. *)
fn no_row():<> VisualRow =
    @{
        start = 0,
        finish = 0,
        width = 0,
        line = 0,
        ordinal = 0,
        px = 0,
        height = 0,
        ascent = 0,
        top = 0,
        indent = 0
    }

(* A record is written from a VisualRow (row_put_at), so its positions are sizes and its extents
   pixels; the words are parsed back into those types once per record. A record that is not one
   is reported and read as no row. *)
fn row_read_at{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}(
    d: !BufN(c),
    b: int(b)
):<1> [k:bool] @(bool(k), VisualRow) = let
    val start = index_below(SIZE_BOUND, row_word(d, b, 0))
    val finish = index_below(SIZE_BOUND, row_word(d, b, 1))
    val height = index_below(ROW_EXTENT_BOUND, row_word(d, b, 6))
    val ascent = index_below(ROW_EXTENT_BOUND, row_word(d, b, 7))
    val ordinal = index_below(SIZE_BOUND, row_word(d, b, 4))
    val top = index_below(ROW_EXTENT_BOUND, row_word(d, b, 8))
    val indent = index_below(ROW_WIDTH_BOUND, row_word(d, b, 9))
    val line = index_below(LINE_BOUND, row_word(d, b, 3))
    val px = index_below(ROW_PX_BOUND, row_word(d, b, 5))

    fn broken(word: Nat):<1> @(bool(false), VisualRow) = let
        val () = println!("event=visual_rows_at status=rejected reason=broken_record word=", word)
    in
        @(false, no_row())
    end
in
    if start < 0 then
        broken(b)
    else if finish < 0 then
        broken(b)
    else if height < 0 then
        broken(b)
    else if ascent < 0 then
        broken(b)
    else if ordinal < 0 then
        broken(b)
    else if top < 0 then
        broken(b)
    else if indent < 0 then
        broken(b)
    else if line < 0 then
        broken(b)
    else if px < 0 then
        broken(b)
    else @(
        true,
        @{
            start = start,
            finish = finish,
            (* A width outside the widths is the pending one (VISUAL_ROW_PENDING_WIDTH). *)
            width = index_below(ROW_WIDTH_BOUND, row_word(d, b, 2)),
            line = line,
            ordinal = ordinal,
            px = px,
            height = height,
            ascent = ascent,
            top = top,
            indent = indent
        }
    )
end

(* Row i of n: the data table holds its n records by its type; false = i is not a row of the
   table (no row was read). *)
fn row_read{c,n,i:nat | c <= SZ_MAX; 40 * n <= c}(
    d: !BufN(c),
    n: int(n),
    i: int(i)
):<1> [b:bool | ~b || i < n] @(bool(b), VisualRow) =
    if i < n then
        row_read_at(d, 10 * i)
    else
        @(false, no_row())

fn row_put_at{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}(
    d: !BufN(c),
    b: int(b),
    row: VisualRow
):<!wrt> void = let
    val () = bufn_set32(d, b, row.start)
    val () = bufn_set32(d, b + 1, row.finish)
    val () = bufn_set32(d, b + 2, row.width)
    val () = bufn_set32(d, b + 3, row.line)
    val () = bufn_set32(d, b + 4, row.ordinal)
    val () = bufn_set32(d, b + 5, row.px)
    val () = bufn_set32(d, b + 6, row.height)
    val () = bufn_set32(d, b + 7, row.ascent)
    val () = bufn_set32(d, b + 8, row.top)
in
    bufn_set32(d, b + 9, row.indent)
end

(* Record k is appended after the table is grown to hold it (k is below VISUAL_ROW_MAX_COUNT). *)
fn row_put{c,k:nat | k < VISUAL_ROW_MAX_S}(
    d: &BufN(c) >> BufN(c2),
    k: int(k),
    row: VisualRow
):<1> #[c2:nat | 40 * k + 40 <= c2; c2 <= SZ_MAX] void = let
    val () = bufn_reserve(d, 40 * k + 40)
in
    row_put_at(d, 10 * k, row)
end

(* Word w of a table: found with its value v, or not found when w is not a word of the table. A
   word outside [0, m) is no value of the table either (the writers store sizes and row counts):
   the same miss. *)
fn word_at{c:nat | c <= SZ_MAX}{m:pos}(b: !BufN(c), w: Nat, m: int(m)):<> WordBelow(m) = let
    val v = (
        if w < bufn_capacity(b) / 4 then
            index_below(m, bufn_get32(b, w))
        else
            NO_INDEX
    ): [v:int | ~1 <= v; v < m] int(v)
in
    if v >= 0 then
        @{found = true, at = v}
    else
        @{found = false, at = 0}
end

(* The pair (line, line + 1): the number of rows of a line. *)
fn word_pair_gap{c:nat | c <= SZ_MAX}(b: !BufN(c), line: DocLineCount):<> RowGapRead = let
    val @{found = ok0, at = lo} = word_at(b, line, VISUAL_ROW_INDEX_BOUND)
    val @{found = ok1, at = hi} = word_at(b, line + 1, VISUAL_ROW_INDEX_BOUND)
in
    if ok0 andalso ok1 then
        @{found = true, at = hi - lo}
    else
        @{found = false, at = 0}
end

(* The pending-line count is the last whole word of the line index: the length is a
   static bound, so the slot is proven; a table shorter than one word has no count. *)
fn pending_slot{c:nat | c <= SZ_MAX}(
    lines: !BufN(c)
):<> [k:int | k < 0 || 4 * k + 4 <= c] int(k) = let
    val q = bufn_len(lines) / 4
in
    if q >= 1 then q - 1 else NO_INDEX
end

fn pending_get{c:nat | c <= SZ_MAX}(lines: !BufN(c)):<1> [n:nat] int(n) = let
    val k = pending_slot(lines)
in
    if k >= 0 then let
        val v = bufn_get32(lines, k)
    in
        if v >= 0 then
            v
        else let
            (* pending_put stores only counts >= 0, so a negative word is not a count. *)
            val () = println!(
                "event=visual_rows_pending status=rejected reason=negative_stored value=",
                v
            )
        in
            0
        end
    end else
        0
end

fn pending_put{c:nat | c <= SZ_MAX}(lines: !BufN(c), count: Nat):<1> void = let
    val k = pending_slot(lines)
in
    if k >= 0 then bufn_set32(lines, k, count) else ()
end

(* The table holds 2 * lines + 2 words (visual_projection_make); a shorter one has no lines.
   The words of the lines are then in the table: 8 * lines + 8 bytes of the capacity. *)
fn table_lines{c:nat | c <= SZ_MAX}(
    lines: !BufN(c)
):<!wrt> [n:nat | n <= DOC_LINE_MAX; n == 0 || 8 * n + 8 <= c] int(n) = let
    val q = bufn_len(lines) / 4
in
    if q >= 2 then (q - 2) / 2 else 0
end

(* Word of line l's target: past the line words, so the word is proven; ~1 for a line outside
   the table. *)
fn target_word{c:nat | c <= SZ_MAX}(
    lines: !BufN(c),
    line: DocLine
):<!wrt> [k:int | ~1 <= k; 4 * k + 4 <= c] int(k) = let
    val n = table_lines(lines)
in
    if line < n then n + 1 + line else NO_INDEX
end

fn target_put{c:nat | c <= SZ_MAX}(
    lines: !BufN(c),
    line: DocLine,
    target: LineTarget
):<1> void = let
    val k = target_word(lines, line)
in
    if k >= 0 then
        bufn_set32(lines, k, target)
    else
        println!("event=visual_rows_set_target status=rejected reason=line_outside line=", line)
end

fn target_read{c:nat | c <= SZ_MAX}(lines: !BufN(c), line: DocLine):<1> WordRead = let
    val k = target_word(lines, line)
in
    if k >= 0 then let
        val [v:int] v = bufn_get32(lines, k)
    in
        @{found = true, value = v}
    end else
        @{found = false, value = 0}
end

implement visual_rows_lines(rows) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val v = table_lines(l)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

implement visual_rows_target(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val v = target_read(l, line)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

implement visual_rows_set_target(rows, line, target) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val () = target_put(l, line, target)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    ()
end

implement visual_rows_count(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val v = word_pair_gap(l, line)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

implement visual_rows_at(rows, i) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
in
    row_read(d, n, i)
end

implement visual_rows_first(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val v = word_at(l, line, VISUAL_ROW_INDEX_BOUND)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

(* The line table is grown to hold word `line` first, so the store is proven. *)
implement visual_rows_close_line(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val () = bufn_reserve(l, 4 * line + 4)
    val () = bufn_set32(l, line, n)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    ()
end

(* Word `source` of the projection map; a negative source is a miss. *)
fn offset_at{c:nat | c <= SZ_MAX}(map: !BufN(c), source: int):<> WordBelow(SZ_MAX + 1) = let
    val at = index_below(SIZE_BOUND, source)
in
    if at >= 0 then
        word_at(map, at, SIZE_BOUND)
    else
        @{found = false, at = 0}
end

implement visual_rows_offset(rows, source) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(m)
    val v = offset_at(m, source)
    val () = buf_unindex_var(m)
    prval () = fold@(rows)
in
    v
end

(* false = the table is full (VISUAL_ROW_MAX_COUNT rows) and the row was not stored. *)
implement visual_rows_append(rows, row) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val count = n
in
    if count >= VISUAL_ROW_MAX_COUNT then let
        prval () = fold@(rows)
    in
        false
    end else let
        val () = row_put(d, count, row)
        val () = n := count + 1
        prval () = fold@(rows)
    in
        true
    end
end

(* The rows of [lo, hi) are searched: every step moves lo up past mid or hi down to mid, so
   the range hi - lo shrinks by at least one (the measure); an empty range ends the search.
   The rows are read with visual_rows_at;
   a probe outside the table (impossible inside [0, n)) ends the search with a miss. *)
fun search{lo,hi:nat | lo <= hi; hi < VISUAL_ROW_INDEX_BOUND_S} .<hi-lo>. (
    rows: !VisualRows,
    x: int,
    lo: int(lo),
    hi: int(hi)
):<1> WordBelow(VISUAL_ROW_INDEX_BOUND_S) =
    if lo >= hi then let
        (* clamp: the row index below the first row stays at row 0 (lo - 1 would be negative) *)
        val at = (if lo > 0 then lo - 1 else 0): RowCount
    in
        @{found = true, at = at}
    end else let
        val mid = lo + (hi - lo) / 2
        val @(ok, row) = visual_rows_at(rows, mid)
    in
        if not(ok) then
            @{found = false, at = 0}
        else if ile(row.start, x) then
            search(rows, x, mid + 1, hi)
        else
            search(rows, x, lo, mid)
    end

(* false: there is no row to find (an empty table). *)
implement visual_rows_find(rows, offset) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
in
    if n = 0 then
        @{found = false, at = 0}
    else
        search(rows, offset, 0, n)
end

(* A line outside the line table is reported as LineOutsideTable: the caller owns the miss. The
   rows of the data are held by its type, so the width of a line's first row is read untested. *)
fn line_is_pending{cl,cd,n:nat | cl <= SZ_MAX; 40 * n <= cd; cd <= SZ_MAX}(
    l: !BufN(cl),
    d: !BufN(cd),
    n: int(n),
    line: DocLineCount
):<> LinePending = let
    val @{found = ok0, at = first} = word_at(l, line, VISUAL_ROW_INDEX_BOUND)
    val @{found = ok1, at = next} = word_at(l, line + 1, VISUAL_ROW_INDEX_BOUND)
in
    if not(ok0 andalso ok1) then
        LineOutsideTable()
    else if first >= n then
        LineSettled()
    else if first >= next then
        LineSettled()
    else if bufn_get32(d, 10 * first + VISUAL_ROW_WIDTH) = VISUAL_ROW_PENDING_WIDTH then
        LinePending()
    else
        LineSettled()
end

implement visual_rows_line_pending(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val v = line_is_pending(l, d, n, line)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

implement visual_lines_pending(lines, data, n, line) = let
    val () = buf_index_var(lines)
    val v = line_is_pending(lines, data, n, line)
    val () = buf_unindex_var(lines)
in
    v
end

implement visual_rows_pending(rows) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val v = pending_get(l)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

implement visual_rows_set_pending(rows, count) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val () = pending_put(l, count)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    ()
end

implement visual_rows_settle(rows, before, settled) =
    if settled <= before then
        visual_rows_set_pending(rows, before - settled)
    else
        println!(
            "event=visual_rows_set_pending status=rejected reason=negative_count value=",
            before - settled
        )
