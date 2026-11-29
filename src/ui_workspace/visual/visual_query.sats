staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/font.sats"

typedef VisualPoint = @{
    x = int,
    y = int
}

fun visual_caret_point{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): VisualPoint
fun visual_offset_point{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    offset: int,
    colx: int,
    oy: int,
    scroll: int,
    scratch: &Buf >> _
): VisualPoint
(* The source offset under (x, y); 0 when there are no rows. *)
fun visual_click_source{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    x: int,
    y: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): [r:nat] int(r)
