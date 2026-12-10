staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_paint.sats"
staload "core_render/render.sats"

(* Returns the width of the widest row painted. *)
fun visual_draw_slice{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    c: uint,
    scratch: &Buf >> _
): [w:nat] int(w)
(* The same with a weight: a strong slice is also drawn one pixel to the right. *)
fun visual_draw_weighted{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    weight: TextWeight,
    c: uint,
    scratch: &Buf >> _
): [w:nat] int(w)
fun visual_draw_selection{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _
): void
fun visual_draw_band{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    offset: int,
    height: int,
    c: uint,
    scratch: &Buf >> _
): void
