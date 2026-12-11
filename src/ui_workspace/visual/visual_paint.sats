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
(* The same in a face style: each glyph is drawn once, in that style (font_glyph_id), at the
   regular layout's positions. *)
fun visual_draw_styled{nD1,tD1:nat}(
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
    style: FaceStyle,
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
