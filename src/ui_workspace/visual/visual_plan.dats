#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/text/font_text_hit.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/run/font_run.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "ui_workspace/visual/visual_plan.sats"

macdef SHAPE_UNITS_PER_PIXEL = 64
macdef MAX_QUERY_PIXELS = 33554431

fun fallback(f: !Font, rows: !VisualRows, row: VisualRow, scratch: &Buf >> _): FontSpanRead = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val () = buf_clear(scratch)
    val () = buf_append_at(scratch, text, row.start, isub(row.finish, row.start))
in
    font_text_row_plan(f, scratch, isub(row.finish, row.start))
end

fun from_paragraph(
    f: !Font,
    rows: !VisualRows,
    row: VisualRow,
    paragraph: VisualParagraph
): FontSpanRead = let
    val+ VisualParagraph(analysis, base, length, bytes) = paragraph
    val result = font_text_line_plan(f, analysis, isub(row.start, base), isub(row.finish, base))
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val () = visual_paragraph_put(plans, row.line, paragraph)
in
    result
end

fun fresh(f: !Font, rows: !VisualRows, row: VisualRow, scratch: &Buf >> _): FontSpanRead = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val paragraph = visual_paragraph_take(plans, row.line)
in
    case+ paragraph of
    | ~None_vt() => fallback(f, rows, row, scratch)
    | ~Some_vt(analysis) => from_paragraph(f, rows, row, analysis)
end

fun ready(status: FontRunStatus): bool =
    case+ status of
    | FontRunReady() => true
    | FontRunFace() => false
    | FontRunScale() => false
    | FontRunOverflow() => false
    | FontRunRaster() => false
    | FontRunGraph() => false

(* A cached plan is used in place when it still fits the font; otherwise it is disposed. *)
fun borrowed(f: !Font, plans: !VisualPlans, index: int): VisualPlanSlot = let
    val slot = visual_plans_lend(plans, index)
    val fits = (
        case+ slot of
        | VisualPlanEmpty() => false
        | @VisualPlanOwned(saved, layout, charge) => let
                val ok = ready(font_span_check(f, layout))
                prval () = fold@(slot)
            in
                ok
            end
    ): bool
in
    if fits then
        slot
    else let
        val () = visual_plan_slot_release(slot)
    in
        VisualPlanEmpty()
    end
end

(* A row starts row.indent after the column's leading edge (its hanging indent): the left edge,
   or for a right-to-left row the right edge, whose rows end row.indent before it. *)
fun base_x(layout: !FontSpanLayout, row: VisualRow, width: int, colx: int): int =
    iadd(
        colx,
        if ieq(font_span_direction(layout), 1) then
            (* clamp: a row wider than the view (an unbreakable run) leaves no right-align slack and starts at the column *)
            imax(0, isub(width, iadd(row.width, row.indent)))
        else
            row.indent
    )

(* The whole pixels covering a width in shaping units: 0 for 0, else ceil(units / 64), that is
   q + 1 with q = (units - 1) / 64. q + 1 <= units, so it is written units - ((units - q) - 1),
   which needs no upper bound on units. *)
fun pixels_of{w:nat}(units: int(w)): [p:nat] int(p) =
    if units = 0 then
        0
    else let
        val q = (units - 1) / SHAPE_UNITS_PER_PIXEL
    in
        units - ((units - q) - 1)
    end

(* The row's glyphs once; a strong run is struck a second time one pixel to the right (the
   widths stay: nothing about the layout changes). *)
fun paint_weighted{n:nat}(
    f: !Font,
    r: !Rend,
    layout: !FontSpanLayoutOf(n),
    paint: TextPaint,
    x: double,
    y: double,
    color: uint
): FontRunStatus = let
    val status = font_span_paint(f, r, layout, paint, x, y, color)
in
    case+ paint.weight of
    | WeightRegular() => status
    | WeightStrong() =>
        if ready(status) then
            font_span_paint(f, r, layout, paint, x + 1.0, y, color)
        else
            status
end

fun painted(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    row: VisualRow,
    layout: !FontSpanLayout,
    paint: TextPaint,
    colx: int,
    y: int,
    color: uint
): [w:nat] int(w) = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val x = base_x(layout, row, key.width, colx)
    val baseline = if paint.selection then y else iadd(y, row.ascent)
    val status = paint_weighted(f, r, layout, paint, n_i2d(x), n_i2d(baseline), color)
    val units = font_span_width(layout)
in
    if ready(status) then pixels_of(units) else 0
end

implement visual_plan_paint(f, r, rows, index, paint, colx, y, color, scratch) = let
    val @(ok, row) = visual_rows_at(rows, index)
in
    if not(ok) then
        0
    else let
        val+ VisualRows(text, map, lines, data, count, key, plans) = rows
        val slot = borrowed(f, plans, index)
    in
        case+ slot of
        | @VisualPlanOwned(saved, layout, charge) => let
                val w = painted(f, r, rows, row, layout, paint, colx, y, color)
                prval () = fold@(slot)
                val () = visual_plans_return(plans, slot)
            in
                w
            end
        | ~VisualPlanEmpty() => (
                case+ fresh(f, rows, row, scratch) of
                | ~FontSpanRejected(error) => 0
                | ~FontSpanAccepted(layout) => let
                        val w = painted(f, r, rows, row, layout, paint, colx, y, color)
                        val () = visual_plans_put(plans, index, layout)
                    in
                        w
                    end
            )
    end
end

fun queried(
    rows: !VisualRows,
    row: VisualRow,
    layout: !FontSpanLayout,
    colx: int,
    query: TextQuery
): @{base = int, value = int} = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val base = base_x(layout, row, key.width, colx)
    val local_query: TextQuery =
        if query.caret then
            query
        else
            QueryClick(imul(
                (* clamp: a click left of the text origin hits the row start *)
                imin(MAX_QUERY_PIXELS, imax(0, isub(query.value, base))),
                SHAPE_UNITS_PER_PIXEL
            ))
    val value = font_span_text_hit(layout, local_query, isub(row.finish, row.start))
in
    @{base = base, value = value}
end

implement visual_plan_query(f, rows, index, colx, query, scratch) = let
    val @(ok, row) = visual_rows_at(rows, index)
in
    if not(ok) then
        @{base = colx, value = 0}
    else let
        val+ VisualRows(text, map, lines, data, count, key, plans) = rows
        val slot = borrowed(f, plans, index)
    in
        case+ slot of
        | @VisualPlanOwned(saved, layout, charge) => let
                val v = queried(rows, row, layout, colx, query)
                prval () = fold@(slot)
                val () = visual_plans_return(plans, slot)
            in
                v
            end
        | ~VisualPlanEmpty() => (
                case+ fresh(f, rows, row, scratch) of
                | ~FontSpanRejected(error) => @{base = colx, value = 0}
                | ~FontSpanAccepted(layout) => let
                        val v = queried(rows, row, layout, colx, query)
                        val () = visual_plans_put(plans, index, layout)
                    in
                        v
                    end
            )
    end
end
