staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/text/span/font_span_types.sats"
staload "core_render/render.sats"

(* Where a row or a rule of it is painted: the row's place in the window and an offset inside it. *)
stadef PAINT_Y_MAX = WINDOW_Y_MAX + 3 * PX_SUM_MAX
typedef PaintY = [v:int | ~PAINT_Y_MAX <= v; v <= PAINT_Y_MAX] int(v)

(* The left edge of a text column: the deepest embed's (TEXT_X_MAX of ui_render.sats), or a little
   left of the window. *)
stadef COLX_MIN = ~134217728
stadef COLX_MAX = 536870912
typedef ColX = [x:int | COLX_MIN <= x; x <= COLX_MAX] int(x)
(* Where a row's text starts: the column and the row's inset in it. *)
stadef BASE_X_MAX = COLX_MAX + ROW_WIDTH_MAX
typedef BaseX = [x:int | COLX_MIN <= x; x <= BASE_X_MAX] int(x)

(* The painted width of a row of a line, units wide in 26.6: the pixels it covers, rounded up. A
   paint that stopped (every status but FontRunReady) is reported on f with its reason
   (ReportShapedRefused) and covers none. *)
fun visual_painted_width(
    f: !Font,
    status: FontRunStatus,
    line: DocLine,
    units: FontSpanWidth
):<!wrt> RowPixels

(* The painted width in pixels, rounded up (0 when nothing was painted). *)
fun visual_plan_paint(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    index: RowIndex,
    paint: TextPaint,
    colx: ColX,
    y: PaintY,
    color: uint,
    scratch: &Buf >> _
):<1> RowPixels

(* What is asked of a row: the caret at a byte of it, or the byte under a click at x (QueryCaret,
   QueryClick of font_hit.sats). A click may be left of the column. *)
typedef VisualQuery = [b:bool][v:int | v >= COLX_MIN; ~b || v >= 0] @{
    caret = bool(b),
    value = int(v)
}

(* The start of the row's text and, from it, the caret's pixels or, for a click, the byte offset
   in the row. *)
typedef VisualHit = @{
    base = BaseX,
    value = Sz
}

fun visual_plan_query(
    f: !Font,
    rows: !VisualRows,
    index: RowIndex,
    colx: ColX,
    query: VisualQuery,
    scratch: &Buf >> _
):<1> VisualHit
