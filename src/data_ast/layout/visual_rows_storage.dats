#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_ast/layout/visual_rows.sats"
#include "data_ast/layout/layout_gate.hats"

(* A table of words lies in one Buf (SZ_MAX bytes): a word index is below 2^28. *)
macdef VISUAL_TABLE_WORD_BOUND = 268435456

implement visual_rows_dispose(rows) = let
    val+ ~VisualRows(text, map, lines, data, n, key, plans) = rows
    val () = visual_plans_dispose(plans)
    val () = buf_free(text)
    val () = buf_free(map)
    val () = buf_free(lines)
in
    buf_free(data)
end

fun projection(a: VisualProjection, b: VisualProjection): bool =
    case+ a of
    | VisualSource() => (
            case+ b of
            | VisualSource() => true
            | VisualRendered() => false
        )
    | VisualRendered() => (
            case+ b of
            | VisualSource() => false
            | VisualRendered() => true
        )

(* Faces load lazily while shaping. Rows built while a face was not loaded yet
   never needed it (shaping would have loaded it), so a later load of that face
   keeps them valid; any other face change does not. *)
fun same_face(font: int, generation: int, current: int, current_generation: int): bool =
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

(* The four Bufs of VisualRows are plain owners shared with the wrap/paint
   modules, so each accessor opens a local BufN view of the ones it touches
   (val+ @VisualRows unfolds the fields as variables; buf_index_var /
   buf_unindex_var switch them in place). Row records (VISUAL_ROW_WORDS words)
   are parsed once per record: the row index against the row count, the word
   indices inside a record are then proven from that single parse. *)
fun row_word{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}{f:nat | f < 10}(
    d: !BufN(c),
    b: int(b),
    f: int(f)
): int = bufn_get32(d, b + f)

fun row_read_at{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}(d: !BufN(c), b: int(b)): VisualRow =
    @{
        start = row_word(d, b, 0),
        finish = row_word(d, b, 1),
        width = row_word(d, b, 2),
        line = row_word(d, b, 3),
        ordinal = row_word(d, b, 4),
        px = row_word(d, b, 5),
        height = row_word(d, b, 6),
        ascent = row_word(d, b, 7),
        top = row_word(d, b, 8),
        indent = row_word(d, b, 9)
    }

(* Row i of n: the data table is first given the capacity of its n records as a
   static index (bufn_reserve is a no-op while the owner invariant holds). The
   caller's row index is parsed once against n by a static branch; false = i is
   not a row of the table (no row was read). *)
fun no_row(): VisualRow =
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

fun row_read{c,n:nat | c <= SZ_MAX; 40 * n <= c}(
    d: !BufN(c),
    n: int(n),
    i: int
): @(bool, VisualRow) = let
    val k = index_below(n, i)
in
    if k >= 0 then
        @(true, row_read_at(d, 10 * k))
    else
        @(false, no_row())
end

fun row_put_at{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}(
    d: !BufN(c),
    b: int(b),
    row: VisualRow
): void = let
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
fun row_put{c,k:nat | k < VISUAL_ROW_MAX_S}(
    d: &BufN(c) >> BufN(c2),
    k: int(k),
    row: VisualRow
): #[c2:nat | c2 <= SZ_MAX] void = let
    val () = bufn_reserve(d, 40 * k + 40)
in
    row_put_at(d, 10 * k, row)
end

(* Word w of a table, parsed once against the table's own capacity by a static
   branch: @(true, v), or @(false, 0) when w is not a word of the table. *)
fun word_at{c:nat | c <= SZ_MAX}(b: !BufN(c), w: int): @(bool, int) = let
    val k = index_below(VISUAL_TABLE_WORD_BOUND, w)
in
    if k >= 0 then (
        if 4 * k + 4 <= bufn_capacity(b) then
            @(true, bufn_get32(b, k))
        else
            @(false, 0)
    ) else
        @(false, 0)
end

(* The pair (line, line + 1): the number of rows of a line. *)
fun word_pair_gap{c:nat | c <= SZ_MAX}(b: !BufN(c), w: int): @(bool, int) = let
    val k = index_below(VISUAL_TABLE_WORD_BOUND, w)
in
    if k >= 0 then let
        val @(ok0, lo) = word_at(b, k)
        val @(ok1, hi) = word_at(b, k + 1)
    in
        @(ok0 andalso ok1, isub(hi, lo))
    end else
        @(false, 0)
end

(* The pending-line count is the last whole word of the line index: the length is a
   static bound, so the slot is proven; a table shorter than one word has no count. *)
fun pending_slot{c:nat | c <= SZ_MAX}(
    lines: !BufN(c)
): [k:int | k < 0 || 4 * k + 4 <= c] int(k) = let
    val q = bufn_len(lines) / 4
in
    if q >= 1 then q - 1 else NO_INDEX
end

fun pending_get{c:nat | c <= SZ_MAX}(lines: !BufN(c)): [n:nat] int(n) = let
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

(* A negative count is rejected visibly; the stored count stays as it was. *)
fun pending_put{c:nat | c <= SZ_MAX}(lines: !BufN(c), count: int): void = let
    val k = pending_slot(lines)
in
    if k >= 0 then (
        if ige(count, 0) then
            bufn_set32(lines, k, count)
        else
            println!(
                "event=visual_rows_set_pending status=rejected reason=negative_count value=",
                count
            )
    ) else
        ()
end

(* The table holds 2 * lines + 2 words (visual_projection_make); a shorter one has no lines.
   The words of the lines are then in the table: 8 * lines + 8 bytes of the capacity. *)
fun table_lines{c:nat | c <= SZ_MAX}(
    lines: !BufN(c)
): [n:nat | n == 0 || 8 * n + 8 <= c] int(n) = let
    val q = bufn_len(lines) / 4
in
    if q >= 2 then (q - 2) / 2 else 0
end

(* Word of line l's target: past the line words, so the word is proven; ~1 for a line outside
   the table. *)
fun target_word{c:nat | c <= SZ_MAX}(
    lines: !BufN(c),
    line: int
): [k:int | ~1 <= k; 4 * k + 4 <= c] int(k) = let
    val n = table_lines(lines)
    val at = index_below(n, line)
in
    if at >= 0 then n + 1 + at else NO_INDEX
end

fun target_put{c:nat | c <= SZ_MAX}(lines: !BufN(c), line: int, target: int): void = let
    val k = target_word(lines, line)
in
    if k >= 0 then
        bufn_set32(lines, k, target)
    else
        println!("event=visual_rows_set_target status=rejected reason=line_outside line=", line)
end

fun target_read{c:nat | c <= SZ_MAX}(lines: !BufN(c), line: int): @(bool, int) = let
    val k = target_word(lines, line)
in
    if k >= 0 then
        @(true, bufn_get32(lines, k))
    else
        @(false, 0)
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

(* The row count is a field of the owner: parsed once against the row bound. *)
implement visual_rows_at(rows, i) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val count = index_below(VISUAL_ROW_INDEX_BOUND, n)
    val row = (
        if count >= 0 then let
            val () = buf_index_var(d)
            val () = bufn_reserve(d, 40 * count)
            val r = row_read(d, count, i)
            val () = buf_unindex_var(d)
        in
            r
        end else let
            val reason = (
                if ilt(n, 0) then
                    "negative_count"
                else
                    "beyond_max"
            ): string
            val () = println!("event=visual_rows_at status=rejected reason=", reason, " value=", n)
        in
            @(false, no_row())
        end
    ): @(bool, VisualRow)
    prval () = fold@(rows)
in
    row
end

implement visual_rows_first(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val v = word_at(l, line)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

(* The line table is grown to hold word `line` first, so the store is proven. *)
implement visual_rows_close_line(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val at = index_below(VISUAL_LINE_COUNT_BOUND, line)
    val () = (
        if at >= 0 then let
            val () = buf_index_var(l)
            val () = bufn_reserve(l, 4 * at + 4)
            val () = bufn_set32(l, at, n)
            val () = buf_unindex_var(l)
        in
            ()
        end else let
            val reason = (
                if ilt(line, 0) then
                    "negative_line"
                else
                    "beyond_lines"
            ): string
        in
            println!(
                "event=visual_rows_close_line status=rejected reason=",
                reason,
                " value=",
                line
            )
        end
    )
    prval () = fold@(rows)
in
    ()
end

implement visual_rows_offset(rows, source) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(m)
    val v = word_at(m, source)
    val () = buf_unindex_var(m)
    prval () = fold@(rows)
in
    v
end

fun append(rows: &VisualRows >> VisualRows, row: VisualRow): bool = let
    val+ ~VisualRows(t, m, l, old, n, k, plans) = rows
    var d: Buf = old
    val c = index_below(VISUAL_ROW_MAX_COUNT, n)
    val stored = (
        if c >= 0 then let
            val () = buf_index_var(d)
            val () = row_put(d, c, row)
            val () = buf_unindex_var(d)
        in
            true
        end else let
            val () =
                println!("event=visual_rows_append status=rejected reason=negative_count value=", n)
        in
            false
        end
    ): bool
in
    rows := VisualRows(t, m, l, d, if stored then c + 1 else n, k, plans);
    stored
end

(* false = the table is full (VISUAL_ROW_MAX_COUNT rows) and the row was not stored. *)
implement visual_rows_append(rows, row) = let
    val+ VisualRows(t, m, l, data, n, k, plans) = rows
in
    if ige(n, VISUAL_ROW_MAX_COUNT) then
        false
    else
        append(rows, row)
end

(* The rows of [lo, hi) are searched: every step moves lo up past mid or hi down to mid, so
   the range hi - lo shrinks by at least one (the measure); an empty range ends the search.
   The rows are read from the data table with the same parsed-index read as visual_rows_at;
   a probe outside the table (impossible inside [0, n)) ends the search with a miss. *)
fun search{lo,hi:nat | lo <= hi; hi < VISUAL_ROW_INDEX_BOUND_S} .<hi-lo>. (
    rows: !VisualRows,
    x: int,
    lo: int(lo),
    hi: int(hi)
): @(bool, int) =
    if lo >= hi then
    (* clamp: the row index below the first row stays at row 0 (lo - 1 would be negative) *)
    @(true, if lo > 0 then lo - 1 else 0) else let
        val mid = lo + (hi - lo) / 2
        val @(ok, row) = visual_rows_at(rows, mid)
    in
        if not(ok) then
            @(false, 0)
        else if ile(row.start, x) then
            search(rows, x, mid + 1, hi)
        else
            search(rows, x, lo, mid)
    end

(* false: there is no row to find (an empty table). *)
implement visual_rows_find(rows, offset) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val c = index_below(VISUAL_ROW_INDEX_BOUND, n)
in
    if c <= 0 then
        @(false, 0)
    else
        search(rows, offset, 0, c)
end

(* A line outside the line table, or whose first row is outside the row data, is
   reported as LineOutsideTable: the caller owns the miss. *)
fun line_is_pending{cl,cd:nat | cl <= SZ_MAX; cd <= SZ_MAX}(
    l: !BufN(cl),
    d: !BufN(cd),
    n: int,
    line: int
): LinePending = let
    val at = index_below(VISUAL_TABLE_WORD_BOUND, line)
in
    if at < 0 then
        LineOutsideTable()
    else let
        val @(ok0, first) = word_at(l, at)
        val @(ok1, next) = word_at(l, at + 1)
    in
        if not(ok0 andalso ok1) then
            LineOutsideTable()
        else if ilt(first, n) andalso ilt(first, next) then let
            val f = index_below(VISUAL_ROW_INDEX_BOUND, first)
        in
            if f >= 0 then let
                val @(okw, w) = word_at(d, VISUAL_ROW_WORDS * f + VISUAL_ROW_WIDTH)
            in
                if not(okw) then
                    LineOutsideTable()
                else if ieq(w, VISUAL_ROW_PENDING_WIDTH) then
                    LinePending()
                else
                    LineSettled()
            end else
                LineOutsideTable()
        end else
            LineSettled()
    end
end

implement visual_rows_line_pending(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val () = buf_index_var(l)
    val () = buf_index_var(d)
    val v = line_is_pending(l, d, n, line)
    val () = buf_unindex_var(d)
    val () = buf_unindex_var(l)
    prval () = fold@(rows)
in
    v
end

implement visual_lines_pending(lines, data, n, line) = let
    val () = buf_index_var(lines)
    val () = buf_index_var(data)
    val v = line_is_pending(lines, data, n, line)
    val () = buf_unindex_var(data)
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
