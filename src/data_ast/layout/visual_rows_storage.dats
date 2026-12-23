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
staload "data_font/resources/face_id.sats"
staload "data_ast/layout/visual_rows.sats"
#include "data_ast/layout/layout_gate.hats"
#include "mem_array.hats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"

(* The first value past the positions of the projection map (Sz). *)
macdef SIZE_BOUND = 1073741824
(* The first value past the row extents (PxSumNat), past the widths (ROW_WIDTH_MAX) and past the font
   sizes (ROW_PX_MAX). *)
macdef ROW_EXTENT_BOUND = 134217729
macdef ROW_WIDTH_BOUND = 33554433
macdef ROW_PX_BOUND = 97

(* ---- the line table ---- *)

fn place_unset():<> LinePlace = @{first = 0, before = 0, target = 0}

implement row_lines_make(n) = let
    val places = n + 1
in
    ROW_LINES(mem_array_make_elt<LinePlace>(i2sz(places), place_unset()), places, 0)
end

implement row_lines_free(lines) = let
    val+ ~ROW_LINES(places, room, _) = lines
in
    mem_array_free<LinePlace>(places, i2sz(room))
end

implement row_lines_bytes(lines) = let
    val+ ROW_LINES(_, room, _) = lines
in
    mem_bytes_array(room, sizeof<LinePlace>)
end

(* Place `line`; not found when the table has none. *)
fn place_at(lines: !RowLines, line: Nat):<!ntm> [b:bool] @(bool(b), LinePlace) = let
    val+ ROW_LINES(places, room, _) = lines
in
    if line < room then
        @(true, arrayptr_get_at_gint<LinePlace>(places, line))
    else
        @(false, place_unset())
end

(* Place `line` written, in a table grown to hold it. *)
fn place_put(lines: &RowLines >> _, line: DocLineCount, place: LinePlace):<1> void = let
    val+ @ROW_LINES(places, room, _) = lines
    val held = room
in
    if line < held then let
        val () = arrayptr_set_at_gint<LinePlace>(places, line, place)
        prval () = fold@(lines)
    in
    end else let
        val wider = line + 1
        val () = places := mem_array_grow<LinePlace>(places, i2sz(held), i2sz(wider), place_unset())
        val () = room := wider
        val () = arrayptr_set_at_gint<LinePlace>(places, line, place)
        prval () = fold@(lines)
    in
    end
end

fun places_begin{l:addr}{p,i:nat | i <= p; p <= DOC_LINE_MAX + 1} .<p-i>. (
    places: !arrayptr(LinePlace, l, p),
    p: int(p),
    i: int(i)
):<!ntm,!wrt> void =
    if i < p then let
        val place = arrayptr_get_at_gint<LinePlace>(places, i)
        val begun: LinePlace = @{first = place.first, before = place.first, target = place.target}
        val () = arrayptr_set_at_gint<LinePlace>(places, i, begun)
    in
        places_begin(places, p, i + 1)
    end else
        ()

(* ---- the rows ---- *)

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

implement row_column_make{c}(room) =
    ROW_COLUMN(mem_array_make_elt<VisualRow>(i2sz(room), no_row()), room, BottomsNone())

implement node_bottoms_free(bottoms) =
    case+ bottoms of
    | ~BottomsNone() => ()
    | ~BOTTOMS(held, room, _) => mem_array_free<Nat>(held, i2sz(room))

implement row_column_free(rows) = let
    val+ ~ROW_COLUMN(held, room, bottoms) = rows
    val () = mem_array_free<VisualRow>(held, i2sz(room))
in
    node_bottoms_free(bottoms)
end

implement row_column_room(rows) = let
    val+ ROW_COLUMN(_, room, _) = rows
in
    room
end

fn bottoms_bytes(bottoms: !NodeBottoms):<> MemBytes =
    case+ bottoms of
    | BottomsNone() => 0LL
    | BOTTOMS(_, room, _) => mem_bytes_array(room, sizeof<Nat>)

implement row_column_bytes(rows) = let
    val+ ROW_COLUMN(_, room, bottoms) = rows
in
    mem_bytes_add(mem_bytes_array(room, sizeof<VisualRow>), bottoms_bytes(bottoms))
end

implement row_column_get(rows, i) = let
    val+ ROW_COLUMN(held, _, _) = rows
in
    arrayptr_get_at_gint<VisualRow>(held, i)
end

(* Room for k rows: a column with less at least doubles, up to every row there may be. *)
fn column_widen{c,k:nat | k <= VISUAL_ROW_MAX_S}(
    rows: &RowColumn(c) >> RowColumn(c2),
    k: int(k)
):<1> #[c2:nat | c <= c2; k <= c2; c2 <= VISUAL_ROW_MAX_S] void = let
    val+ @ROW_COLUMN(held, room, _) = rows
    val before = room
in
    if k <= before then let
        prval () = fold@(rows)
    in
    end else let
        (* clamp: twice the room, up to every row there may be *)
        val wider = max(k, min(2 * before, VISUAL_ROW_MAX_COUNT))
        val () = held := mem_array_grow<VisualRow>(held, i2sz(before), i2sz(wider), no_row())
        val () = room := wider
        prval () = fold@(rows)
    in
    end
end

implement row_column_put(rows, k, row) = let
    val () = column_widen(rows, k + 1)
    val+ @ROW_COLUMN(held, _, _) = rows
    val () = arrayptr_set_at_gint<VisualRow>(held, k, row)
    prval () = fold@(rows)
in
end

fun rows_copy
    {l1,l2:addr}
    {c,s,n,f,k:nat | n + k <= c; f + k <= s; c <= VISUAL_ROW_MAX_S; s <= VISUAL_ROW_MAX_S}
    .<k>.
(
    into: !arrayptr(VisualRow, l1, c),
    n: int(n),
    from: !arrayptr(VisualRow, l2, s),
    first: int(f),
    left: int(k)
):<!ntm,!wrt> void =
    if left = 0 then
        ()
    else let
        val row = arrayptr_get_at_gint<VisualRow>(from, first)
        val () = arrayptr_set_at_gint<VisualRow>(into, n, row)
    in
        rows_copy(into, n + 1, from, first + 1, left - 1)
    end

implement row_column_append(rows, n, source, first, count) = let
    val () = column_widen(rows, n + count)
    val+ @ROW_COLUMN(held, _, _) = rows
    val+ ROW_COLUMN(from, room, _) = source
    val () = rows_copy(held, n, from, first, count)
    prval () = fold@(rows)
in
end

(* The same room, no node in it. *)
fn bottoms_unindexed(bottoms: NodeBottoms):<!wrt> NodeBottoms = let
    val () =
        case+ bottoms of
        | BottomsNone() => ()
        | @BOTTOMS(_, _, indexed) => let
                val () = indexed := 0
                prval () = fold@(bottoms)
            in
            end
in
    bottoms
end

implement row_column_lend_index(from, into) = let
    val+ @ROW_COLUMN(_, _, given) = from
    val lent = given
    val () = given := BottomsNone()
    prval () = fold@(from)
    val+ @ROW_COLUMN(_, _, bottoms) = into
    val old = bottoms
    val () = bottoms := bottoms_unindexed(lent)
    prval () = fold@(into)
in
    node_bottoms_free(old)
end

(* ---- the row records of the workers ---- *)

fn row_words_put{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}(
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

implement row_words_append(out, row) = let
    val () = buf_index_var(out)
    val word = bufn_len(out) / 4
    val () = bufn_reserve(out, 4 * word + 40)
    val () = row_words_put(out, word, row)
    val () = bufn_set_len(out, 4 * word + 40)
in
    buf_unindex_var(out)
end

(* A word of a record, parsed against the bound n of its kind (~1: the word is no such value). *)
fn row_field{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}{n:nat}{f:nat | f < 10}(
    n: int(n),
    d: !BufN(c),
    b: int(b),
    f: int(f)
):<> [k:int | ~1 <= k; k < n] int(k) = index_below(n, bufn_get32(d, b + f))

implement row_words_read(d, b, a, line) = let
    val start = row_field(SIZE_BOUND, d, b, 0)
    val finish = row_field(SIZE_BOUND, d, b, 1)
    val ordinal = row_field(SIZE_BOUND, d, b, 4)
    val px = row_field(ROW_PX_BOUND, d, b, 5)
    val height = row_field(ROW_EXTENT_BOUND, d, b, 6)
    val ascent = row_field(ROW_EXTENT_BOUND, d, b, 7)
    val top = row_field(ROW_EXTENT_BOUND, d, b, 8)
    val indent = row_field(ROW_WIDTH_BOUND, d, b, 9)
in
    if start < 0 then
        @(false, no_row())
    else if finish < 0 then
        @(false, no_row())
    else if start > SZ_MAX_VALUE - a then
        @(false, no_row())
    else if finish > SZ_MAX_VALUE - a then
        @(false, no_row())
    else if ordinal < 0 then
        @(false, no_row())
    else if px < 0 then
        @(false, no_row())
    else if height < 0 then
        @(false, no_row())
    else if ascent < 0 then
        @(false, no_row())
    else if top < 0 then
        @(false, no_row())
    else if indent < 0 then
        @(false, no_row())
    else @(
        true,
        @{
            start = start + a,
            finish = finish + a,
            (* a width outside the widths is the pending one (VISUAL_ROW_PENDING_WIDTH) *)
            width = row_field(ROW_WIDTH_BOUND, d, b, 2),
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

implement visual_rows_dispose(rows) = let
    val+ ~VisualRows(text, map, lines, data, n, key, plans) = rows
    val () = visual_plans_dispose(plans)
    val () = buf_free(text)
    val () = buf_free(map)
    val () = row_lines_free(lines)
in
    row_column_free(data)
end

implement visual_rows_lend_index(old, rows) = let
    val+ @VisualRows(_, _, _, from, _, _, _) = old
    val+ @VisualRows(_, _, _, into, _, _, _) = rows
    val () = row_column_lend_index(from, into)
    prval () = fold@(old)
    prval () = fold@(rows)
in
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
fn same_face(
    font: FaceIdRead,
    generation: Nat,
    current: FaceIdRead,
    current_generation: Nat
):<> bool = font < 0 orelse (font = current andalso generation = current_generation)

(* The view range moves with every edit (its end is the text length when unbounded); it only
   decides per line whether the line is shaped, which the carried line's target records. *)
implement visual_key_carry_matches(a, k) =
    a.width = k.width
        andalso a.px = k.px
        andalso a.height = k.height
        andalso a.ascent = k.ascent
        andalso same_face(a.primary, a.primaryGeneration, k.primary, k.primaryGeneration)
        andalso same_face(a.fallback, a.fallbackGeneration, k.fallback, k.fallbackGeneration)
        andalso same_face(a.symbol, a.symbolGeneration, k.symbol, k.symbolGeneration)
        andalso same_face(a.emoji, a.emojiGeneration, k.emoji, k.emojiGeneration)
        andalso projection(a.projection, k.projection)

implement visual_key_context_matches(a, k) =
    a.width = k.width
        andalso a.px = k.px
        andalso a.sourceStart = k.sourceStart
        andalso a.sourceFinish = k.sourceFinish
        andalso a.rawStart = k.rawStart
        andalso a.rawFinish = k.rawFinish
        andalso a.height = k.height
        andalso a.ascent = k.ascent
        andalso same_face(a.primary, a.primaryGeneration, k.primary, k.primaryGeneration)
        andalso same_face(a.fallback, a.fallbackGeneration, k.fallback, k.fallbackGeneration)
        andalso same_face(a.symbol, a.symbolGeneration, k.symbol, k.symbolGeneration)
        andalso same_face(a.emoji, a.emojiGeneration, k.emoji, k.emojiGeneration)
        andalso projection(a.projection, k.projection)

implement visual_rows_matches(rows, k) = let
    val+ VisualRows(t, m, l, d, n, a, plans) = rows
in
    a.version = k.version andalso visual_key_context_matches(a, k)
end

(* A place read as the first row of its line. *)
implement visual_rows_first(rows, line) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val @(ok, place) = place_at(l, line)
    val first = place.first
in
    if ok then
        @{found = true, at = first}
    else
        @{found = false, at = 0}
end

implement visual_rows_count(rows, line) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val @(ok, here) = place_at(l, line)
    val @(ok_next, next) = place_at(l, line + 1)
    val gap = next.first - here.first
in
    if ok andalso ok_next then
        @{found = true, at = gap}
    else
        @{found = false, at = 0}
end

implement visual_rows_lines(rows) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val+ ROW_LINES(_, room, _) = l
in
    room - 1
end

implement visual_rows_target(rows, line) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val @(ok, place) = place_at(l, line)
    val target = place.target
in
    if ok andalso line < visual_rows_lines(rows) then
        @{found = true, value = target}
    else
        @{found = false, value = 0}
end

implement visual_rows_close_line(rows, line) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val @(_, held) = place_at(l, line)
    val () = place_put(l, line, @{first = n, before = held.before, target = held.target})
    prval () = fold@(rows)
in
end

implement visual_rows_open_line(rows, line, target) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val @(_, held) = place_at(l, line)
    val () = place_put(l, line, @{first = n, before = held.before, target = target})
    prval () = fold@(rows)
in
end

implement visual_rows_splice_begin(rows) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val+ @ROW_LINES(places, room, _) = l
    val () = places_begin(places, room, 0)
    prval () = fold@(l)
    prval () = fold@(rows)
in
end

implement visual_rows_line_before(rows, line) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val @(ok, here) = place_at(l, line)
    val @(ok_next, next) = place_at(l, line + 1)
    val first = here.before
    val count = next.before - first
in
    if count < 0 then
        @{found = false, first = 0, count = 0}
    else if ok andalso ok_next then
        @{found = true, first = first, count = count}
    else
        @{found = false, first = 0, count = 0}
end

implement visual_rows_at(rows, i) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
in
    if i < n then
        @(true, row_column_get(d, i))
    else
        @(false, no_row())
end

(* Word w of the projection map: found with its value, or not found when w is not a word of the map or
   holds no position (the writers store sizes). *)
fn offset_at{c:nat | c <= SZ_MAX}(map: !BufN(c), source: intGte(~1)):<> WordBelow(SZ_MAX + 1) = let
    val v = (
        if source < 0 then
            NO_INDEX
        else if source < bufn_len(map) / 4 then
            index_below(SIZE_BOUND, bufn_get32(map, source))
        else
            NO_INDEX
    ): [v:int | ~1 <= v; v <= SZ_MAX] int(v)
in
    if v >= 0 then
        @{found = true, at = v}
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
        val () = row_column_put(d, count, row)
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
    x: Nat,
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
        else if row.start <= x then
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

(* Whether the rows first .. next - 1 of a line, of the n rows of d, begin with a placeholder. *)
fn rows_are_pending{c,n:nat | n <= c}(
    d: !RowColumn(c),
    n: int(n),
    first: RowIndex,
    next: RowIndex
):<!ntm> LinePending =
    if first >= n then
        LineSettled()
    else if first >= next then
        LineSettled()
    else let
        val row = row_column_get(d, first)
    in
        if row.width = VISUAL_ROW_PENDING_WIDTH then
            LinePending()
        else
            LineSettled()
    end

(* A line outside the line table is reported as LineOutsideTable: the caller owns the miss. *)
implement visual_rows_line_pending(rows, line) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val @(ok, here) = place_at(l, line)
    val @(ok_next, next) = place_at(l, line + 1)
in
    if ok andalso ok_next then
        rows_are_pending(d, n, here.first, next.first)
    else
        LineOutsideTable()
end

implement visual_rows_line_was_pending(rows, data, count, line) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val @(ok, here) = place_at(l, line)
    val @(ok_next, next) = place_at(l, line + 1)
in
    if ok andalso ok_next then
        rows_are_pending(data, count, here.before, next.before)
    else
        LineOutsideTable()
end

implement visual_rows_pending(rows) = let
    val+ VisualRows(t, m, l, d, n, k, plans) = rows
    val+ ROW_LINES(_, _, pending) = l
in
    pending
end

implement visual_rows_set_pending(rows, count) = let
    val+ @VisualRows(t, m, l, d, n, k, plans) = rows
    val+ @ROW_LINES(_, _, pending) = l
    val () = pending := count
    prval () = fold@(l)
    prval () = fold@(rows)
in
end

implement visual_rows_settle(rows, before, settled) =
    if settled <= before then let
        val () = visual_rows_set_pending(rows, before - settled)
    in
        RowsSettled()
    end else
        RowsOverSettled()
