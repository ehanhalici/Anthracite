staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
fun visual_draw_slice{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),a: int,b: int,colx: int,oy: int,scroll: int,lh: int,ph: int,c: uint,scratch: &Buf >> _): int
fun visual_draw_selection{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),colx: int,oy: int,scroll: int,lh: int,scratch: &Buf >> _): void
fun visual_draw_band{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),a: int,b: int,colx: int,oy: int,scroll: int,lh: int,ph: int,
  offset: int,height: int,c: uint,scratch: &Buf >> _): void
