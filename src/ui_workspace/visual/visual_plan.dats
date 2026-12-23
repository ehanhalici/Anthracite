#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"
staload "mem.sats"
staload "ui_workspace/common/ui_common.sats"
staload "os/cstr.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"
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
staload "ui_workspace/visual/visual_plan.sats"
staload "foundation/work_tally.sats"

macdef SHAPE_UNITS_PER_PIXEL = 64
macdef MAX_QUERY_PIXELS = 33554431

(* A row the font could not shape is drawn as nothing and named once in the work report. *)
fn unshaped_reason(error: FontSpanFailure):<> string =
    case+ error of
    | SpanAnalysis() => "plan_analysis"
    | SpanItems() => "plan_items"
    | SpanContext() => "plan_context"
    | SpanShaping() => "plan_shaping"
    | SpanCapacity() => "plan_capacity"
    | SpanOverflow() => "plan_overflow"
    | SpanParagraph() => "plan_paragraph"
    | SpanMissing() => "plan_missing"
    | SpanUnsupported() => "plan_unsupported"

fn unshaped(f: !Font, error: FontSpanFailure, row: VisualRow):<1> void =
    font_report(f, ReportShapedRefused(unshaped_reason(error), row.line))

fn fallback(f: !Font, rows: !VisualRows, row: VisualRow, scratch: &Buf >> _):<1> FontSpanRead = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val () = buf_clear(scratch)
    val first = row.start
    val last = row.finish
in
    if first <= last then (
        case+ buffer_append_sized(scratch, text, first, last - first) of
        | RangeCopied() => font_text_row_plan(f, scratch, last - first)
        | RangeOutside() => FontSpanRejected(SpanAnalysis())
    ) else
        FontSpanRejected(SpanAnalysis())
end

fn from_paragraph(
    f: !Font,
    rows: !VisualRows,
    row: VisualRow,
    paragraph: VisualParagraph
):<1> FontSpanRead = let
    val+ VisualParagraph(analysis, base, length, bytes) = paragraph
    val result = font_text_line_plan(f, analysis, row.start - base, row.finish - base)
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val () = visual_paragraph_put(plans, row.line, paragraph)
in
    result
end

fn fresh(f: !Font, rows: !VisualRows, row: VisualRow, scratch: &Buf >> _):<1> FontSpanRead = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val paragraph = visual_paragraph_take(plans, row.line)
in
    case+ paragraph of
    | ~None_vt() => fallback(f, rows, row, scratch)
    | ~Some_vt(analysis) => from_paragraph(f, rows, row, analysis)
end

(* A cached plan is used in place when it still fits the font; otherwise it is disposed. *)
fn borrowed(f: !Font, plans: !VisualPlans, index: RowIndex):<1> VisualPlanSlot = let
    val slot = visual_plans_lend(plans, index)
    val fits = (
        case+ slot of
        | VisualPlanEmpty() => false
        | @VisualPlanOwned(saved, layout, charge) => let
                val ok = font_run_ready(font_span_check(f, layout))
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
fn row_inset(layout: !FontSpanLayout, row: VisualRow, width: PxNat):<1> RowPixels =
    if font_span_direction(layout) = 1 then
        (* clamp: a row wider than the view (an unbreakable run) leaves no right-align slack and starts at the column *)
        max(0, width - (row.width + row.indent))
    else
        row.indent

fn base_x(layout: !FontSpanLayout, row: VisualRow, width: PxNat, colx: ColX):<1> BaseX =
    colx + row_inset(layout, row, width)

(* The units of a click right of its row's start. *)
typedef ClickUnits = [u:nat | u <= 2147483584] int(u)

(* A click at x in the units of a row whose text starts at base. *)
fn click_units{x:int | x >= COLX_MIN}(x: int(x), base: BaseX):<> ClickUnits = let
    val off = llint_of_any_int(x) - llint_of_int(base)
in
    if off <= 0LL then
        (* clamp: a click left of the text origin hits the row start *)
        0
    else if off < llint_of_int(MAX_QUERY_PIXELS) then
        int_of_llint(off) * SHAPE_UNITS_PER_PIXEL
    else
        MAX_QUERY_PIXELS * SHAPE_UNITS_PER_PIXEL
end

(* A row whose paint stopped is named in the work report as an unshaped one is, and has no width. *)
fn unpainted(f: !Font, reason: string, line: DocLine):<!wrt> int(0) = let
    val () = font_report(f, ReportShapedRefused(reason, line))
in
    0
end

implement visual_painted_width(f, status, line, units) =
    case+ status of
    | FontRunReady() => font_span_pixels_of(units)
    | FontRunFace() => unpainted(f, "paint_face", line)
    | FontRunScale() => unpainted(f, "paint_scale", line)
    | FontRunOverflow() => unpainted(f, "paint_overflow", line)
    | FontRunRaster() => unpainted(f, "paint_raster", line)
    | FontRunGraph() => unpainted(f, "paint_graph", line)

fn painted(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    row: VisualRow,
    layout: !FontSpanLayout,
    paint: TextPaint,
    colx: ColX,
    y: PaintY,
    color: uint
):<1> RowPixels = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val x = base_x(layout, row, key.width, colx)
    val baseline = if paint.selection then y else y + row.ascent
    (* One pass in the run's face style: a styled run reads its style face's glyphs. *)
    val status = font_span_paint(f, r, layout, paint, n_i2d(x), n_i2d(baseline), color)
in
    visual_painted_width(f, status, row.line, font_span_width(layout))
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
        | ~VisualPlanEmpty() =>
            case+ fresh(f, rows, row, scratch) of
            | ~FontSpanRejected(error) => let
                    val () = unshaped(f, error, row)
                in
                    0
                end
            | ~FontSpanAccepted(layout) => let
                    val w = painted(f, r, rows, row, layout, paint, colx, y, color)
                    val () = visual_plans_put(plans, index, layout)
                in
                    w
                end
    end
end

(* What is asked of the row's layout: a caret's byte as it is, a click in the layout's units. *)
fn row_query{b:bool}{v:int | v >= COLX_MIN; ~b || v >= 0}(
    caret: bool(b),
    value: int(v),
    base: BaseX
):<> TextQuery =
    if caret then
        QueryCaret(value)
    else
        QueryClick(click_units(value, base))

fn queried{b:bool}{v:int | v >= COLX_MIN; ~b || v >= 0}(
    f: !Font,
    rows: !VisualRows,
    row: VisualRow,
    layout: !FontSpanLayout,
    colx: ColX,
    query: @{caret = bool(b), value = int(v)}
):<1> VisualHit = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val base = base_x(layout, row, key.width, colx)
    val asked = row_query(query.caret, query.value, base)
    (* a row ends at or after its start *)
    val length = max(0, row.finish - row.start)
    val value = font_span_text_hit(f, layout, asked, length)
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
                val v = queried(f, rows, row, layout, colx, query)
                prval () = fold@(slot)
                val () = visual_plans_return(plans, slot)
            in
                v
            end
        | ~VisualPlanEmpty() =>
            case+ fresh(f, rows, row, scratch) of
            | ~FontSpanRejected(error) => let
                    val () = unshaped(f, error, row)
                in
                    @{base = colx, value = 0}
                end
            | ~FontSpanAccepted(layout) => let
                    val v = queried(f, rows, row, layout, colx, query)
                    val () = visual_plans_put(plans, index, layout)
                in
                    v
                end
    end
end
