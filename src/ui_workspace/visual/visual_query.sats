staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/visual/visual_plan.sats"

(* The x of a caret: a size right of its row's start. *)
typedef CaretX = [x:int | COLX_MIN <= x; x <= BASE_X_MAX + SZ_MAX] int(x)

typedef VisualPoint = @{
    x = CaretX,
    y = WindowY
}

(* The y of a pointer: a window coordinate, or one moved by the height of a pane's top (a pointer
   dragged far out of the window keeps its place there). *)
stadef POINT_Y_MAX = WINDOW_Y_MAX + 6 * PX_SUM_MAX
typedef PointY = [y:int | ~POINT_Y_MAX <= y; y <= POINT_Y_MAX] int(y)

(* The caret's visual row in document pixels: its top y (the line's y, the row's top pad and
   the rows above it in the line, as painting places it) and its height; found = false when the
   document has no rows. Reads the stored rows only: no shaping, no layout. The flag is the index:
   a miss carries y 0 and height 0 (and line 0). *)
typedef VisualRowSpan = [b:bool][y,h:nat |
    y <= DOC_PX_MAX + DOC_PX_MAX;
    h <= PX_SUM_MAX;
    b || (y == 0 && h == 0)
] @{
    found = bool(b),
    line = DocLine,
    y = llint(y),
    height = int(h)
}

(* The top of a visual row in document pixels: its line's y, the row's top pad and the rows
   above it in the line. *)
fun visual_row_top{nD1,tD1:nat}(d: !DocOf(nD1, tD1), row: VisualRow):<1> DocY

fun visual_caret_row{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> VisualRowSpan
(* The same of the row an offset of the text is in. *)
fun visual_offset_row{nD1,tD1:nat}(d: !DocOf(nD1, tD1), offset: Sz):<1> VisualRowSpan

(* A document y on the visual row next to the caret's, below it or above it, however tall its line is:
   the first row of the next line, the last one of the line before, or the row beside it in its own
   line. Past the last or the first row it is one no other row is at. *)
datatype RowBeside =
    | RowBelow
    | RowAbove

fun visual_row_beside{nD1,tD1:nat}(d: !DocOf(nD1, tD1), side: RowBeside):<1> DocYD
fun visual_caret_point{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> VisualPoint
fun visual_offset_point{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    offset: Sz,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> VisualPoint
(* The source offset under (x, y), a position of the text; 0 when there are no rows. *)
fun visual_click_source{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    x: CaretX,
    y: PointY,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> DocPos
