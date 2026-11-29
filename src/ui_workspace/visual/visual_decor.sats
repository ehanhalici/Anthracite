staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"

fun visual_leaf_background{nD1,tD1:nat}(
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
    style: int,
    scratch: &Buf >> _
): void
fun visual_leaf_rules{nD1,tD1:nat}(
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
    style: int,
    scratch: &Buf >> _
): void
