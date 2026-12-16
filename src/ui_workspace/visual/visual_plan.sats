staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_paint.sats"
staload "core_render/render.sats"

(* Where a row or a rule of it is painted: the row's place in the window and an offset inside it. *)
stadef PAINT_Y_MAX = WINDOW_Y_MAX + 3 * PX_SUM_MAX
typedef PaintY = [v:int | ~PAINT_Y_MAX <= v; v <= PAINT_Y_MAX] int(v)

(* The painted width in pixels, rounded up (0 when nothing was painted). *)
fun visual_plan_paint(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    index: int,
    paint: TextPaint,
    colx: int,
    y: PaintY,
    color: uint,
    scratch: &Buf >> _
): [w:nat] int(w)
fun visual_plan_query(
    f: !Font,
    rows: !VisualRows,
    index: int,
    colx: int,
    query: TextQuery,
    scratch: &Buf >> _
): @{base = int, value = int}
