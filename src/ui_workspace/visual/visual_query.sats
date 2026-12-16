staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"

typedef VisualPoint = @{
    x = int,
    y = WindowY
}

(* The caret's visual row in document pixels: its top y (the line's y, the row's top pad and
   the rows above it in the line, as painting places it) and its height; found = false when
   the document has no rows. Reads the stored rows only: no shaping, no layout. *)
typedef VisualRowSpan = @{
    found = bool,
    line = int,
    y = DocY,
    height = PxSumNat
}

(* The top of a visual row in document pixels: its line's y, the row's top pad and the rows
   above it in the line. *)
fun visual_row_top{nD1,tD1:nat}(d: !DocOf(nD1, tD1), row: VisualRow): DocY

fun visual_caret_row{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): VisualRowSpan
fun visual_caret_point{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: WindowY,
    scroll: DocYD,
    lh: int,
    scratch: &Buf >> _
): VisualPoint
fun visual_offset_point{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    offset: int,
    colx: int,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
): VisualPoint
(* The source offset under (x, y); 0 when there are no rows. *)
fun visual_click_source{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    x: int,
    y: int,
    colx: int,
    oy: WindowY,
    scroll: DocYD,
    lh: int,
    scratch: &Buf >> _
): [r:nat] int(r)
