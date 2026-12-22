staload "ui_workspace/visual/visual_plan.sats"
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_paint.sats"
staload "core_render/render.sats"

(* Where a document is painted: the left edge of its text column, the top of its first line
   before scrolling, the scroll, and the height of the view below that top. *)
typedef PaintPlace = @{
    x = ColX,
    y = WindowY,
    scroll = DocYD,
    h = WindowH
}

(* Returns the width of the widest row painted. *)
fun visual_draw_slice{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: Nat,
    b: Nat,
    place: PaintPlace,
    c: uint,
    scratch: &Buf >> _
):<1> RowPixels
(* The same in a face style: each glyph is drawn once, in that style (font_glyph_id), at the
   regular layout's positions. *)
fun visual_draw_styled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: Nat,
    b: Nat,
    place: PaintPlace,
    style: FaceStyle,
    c: uint,
    scratch: &Buf >> _
):<1> RowPixels
fun visual_draw_selection{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> void
fun visual_draw_band{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: Nat,
    b: Nat,
    place: PaintPlace,
    offset: PxSumNat,
    height: PaintHeight,
    c: uint,
    scratch: &Buf >> _
):<1> void
