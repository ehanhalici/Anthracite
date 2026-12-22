staload "mem.sats"
staload "data_font/resources/font_paint.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
staload "ui_workspace/visual/visual_paint.sats"

fun visual_leaf_background{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: DocPos,
    b: DocPos,
    place: PaintPlace,
    lh: PaintHeight,
    style: StyleBits,
    scratch: &Buf >> _
):<1> void
fun visual_leaf_rules{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: DocPos,
    b: DocPos,
    place: PaintPlace,
    style: StyleBits,
    scratch: &Buf >> _
):<1> void
