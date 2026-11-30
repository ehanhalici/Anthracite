#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/visual_plan.sats"

(* Binary searches below take 32 halving steps (enough for any int range); the step counter is natural,
   so running it out returns the best bound found, as an exhausted range does. *)
macdef SEARCH_STEPS = 32

(* The bound before lo: lo - 1, and 0 when lo is the first position (an empty prefix has no position before it). *)
fun bound_before(lo: int): [r:nat] int(r) = let
    val l = airlock_int(lo)
in
    if l >= 1 then l - 1 else 0
end

fun source{n:nat} .<n>. (
    fuel: int(n),
    rows: !VisualRows,
    value: int,
    lo: int,
    hi: int
): [r:nat] int(r) =
    if fuel = 0 then
        bound_before(lo)
    else if ige(lo, hi) then
        bound_before(lo)
    else let
        val mid = iadd(lo, idiv(isub(hi, lo), 2))
        val @(ok, at) = visual_rows_offset(rows, mid)
    in
        if not(ok) then
            bound_before(lo)
        else if ile(at, value) then
            source(fuel - 1, rows, value, iadd(mid, 1), hi)
        else
            source(fuel - 1, rows, value, lo, mid)
    end

fun caret{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    offset: int,
    colx: int,
    oy: int,
    scroll: int,
    scratch: &Buf >> _
): VisualPoint = let
    val @(ok_at, at) = visual_rows_offset(rows, offset)
    val @(ok_i, i) = visual_rows_find(rows, at)
    val @(ok_row, row) = visual_rows_at(rows, i)
in
    if not(ok_at andalso ok_i andalso ok_row) then
        @{x = colx, y = oy}
    else let
        val () = font_set_px_val(f, row.px)
        val hit = visual_plan_query(f, rows, i, colx, QueryCaret(isub(at, row.start)), scratch)
    in
        @{
            x = iadd(hit.base, hit.value),
            y = isub(
                iadd(
                    oy,
                    iadd(doc_line_y(d, row.line), iadd(row.top, imul(row.ordinal, row.height)))
                ),
                scroll
            )
        }
    end
end

fun fixed_caret{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    offset: int,
    colx: int,
    oy: int,
    scroll: int,
    scratch: &Buf >> _
): VisualPoint = let
    val old = font_get_px(f)
    val point = caret(f, d, rows, offset, colx, oy, scroll, scratch)
    val () = font_set_px_val(f, old)
in
    point
end

implement visual_caret_point(f, d, colx, oy, scroll, lh0, scratch) = let
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => @{x = colx, y = oy}
        | Some_vt(rows) => fixed_caret(f, d, rows, doc_caret(d), colx, oy, scroll, scratch)
    val () = doc_visual_put(d, state)
in
    result
end

fun caret_row_span{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: !VisualRows): VisualRowSpan = let
    val @(ok_at, at) = visual_rows_offset(rows, doc_caret(d))
    val @(ok_i, i) = visual_rows_find(rows, at)
    val @(ok_row, row) = visual_rows_at(rows, i)
in
    if not(ok_at andalso ok_i andalso ok_row) then
        @{found = false, line = 0, y = 0, height = 0}
    else
        @{
            found = true,
            line = row.line,
            y = iadd(doc_line_y(d, row.line), iadd(row.top, imul(row.ordinal, row.height))),
            height = row.height
        }
end

implement visual_caret_row(d) = let
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => @{found = false, line = 0, y = 0, height = 0}
        | Some_vt(rows) => caret_row_span(d, rows)
    val () = doc_visual_put(d, state)
in
    result
end

implement visual_offset_point(f, d, offset, colx, oy, scroll, scratch) = let
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => @{x = colx, y = oy}
        | Some_vt(rows) => fixed_caret(f, d, rows, offset, colx, oy, scroll, scratch)
    val () = doc_visual_put(d, state)
in
    result
end

fun line{nD1,tD1:nat}{n:nat} .<n>. (
    fuel: int(n),
    d: !DocOf(nD1, tD1),
    y: int,
    lo: int,
    hi: int
): [r:nat] int(r) =
    if fuel = 0 then
        bound_before(lo)
    else if ige(lo, hi) then
        bound_before(lo)
    else let
        val mid = iadd(lo, idiv(isub(hi, lo), 2))
    in
        if ile(doc_line_y(d, mid), y) then
            line(fuel - 1, d, y, iadd(mid, 1), hi)
        else
            line(fuel - 1, d, y, lo, mid)
    end

fun click{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    x: int,
    y: int,
    colx: int,
    oy: int,
    scroll: int,
    scratch: &Buf >> _
): [r:nat] int(r) = let
    val yy = iadd(isub(y, oy), scroll)
    val li = line(SEARCH_STEPS, d, yy, 0, doc_nlines(d))
    val @(ok_first, base_i) = visual_rows_first(rows, li)
    val @(ok_row0, row0) = visual_rows_at(rows, base_i)
    (* clamp: a click above the first row of its line (y above the document top) lands on the first row *)
    val rel_y = imax(0, isub(isub(yy, doc_line_y(d, li)), row0.top))
    val @(ok_count, line_rows) = visual_rows_count(rows, li)
    val ordinal = imin(isub(line_rows, 1), idiv(rel_y, imax(1, row0.height)))
    val index = iadd(base_i, ordinal)
    val @(ok_row, row) = visual_rows_at(rows, index)
in
    if not(ok_first andalso ok_row0 andalso ok_count andalso ok_row) then
        0
    else let
        val () = font_set_px_val(f, row.px)
        val hit = visual_plan_query(f, rows, index, colx, QueryClick(x), scratch)
    in
        source(SEARCH_STEPS, rows, iadd(row.start, hit.value), 0, iadd(doc_text_len(d), 1))
    end
end

fun fixed_click{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    x: int,
    y: int,
    colx: int,
    oy: int,
    scroll: int,
    scratch: &Buf >> _
): [r:nat] int(r) = let
    val old = font_get_px(f)
    val result = click(f, d, rows, x, y, colx, oy, scroll, scratch)
    val () = font_set_px_val(f, old)
in
    result
end

implement visual_click_source(f, d, x, y, colx, oy, scroll, lh0, scratch) = let
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => 0
        | Some_vt(rows) => fixed_click(f, d, rows, x, y, colx, oy, scroll, scratch)
    val () = doc_visual_put(d, state)
in
    result
end
