staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
(* Returns the width of the widest row painted. *)
fun visual_draw_slice{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),a: int,b: int,colx: int,oy: int,scroll: int,lh: int,ph: int,c: uint,scratch: &Buf >> _): [w:nat] int(w)
fun visual_draw_selection{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),colx: int,oy: int,scroll: int,lh: int,scratch: &Buf >> _): void
fun visual_draw_band{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),a: int,b: int,colx: int,oy: int,scroll: int,lh: int,ph: int,
  offset: int,height: int,c: uint,scratch: &Buf >> _): void
(* Where a rule sits in each visual row it crosses: under the text (below the row's baseline)
   or through its middle. Rows of a heading are taller than the body line, so the place
   follows the row, not the body line height. *)
datatype VisualRule = RuleUnder | RuleMiddle
fun visual_draw_rule{nD1,tD1:nat}(f: !Font,r: !Rend,d: !DocOf(nD1, tD1),a: int,b: int,colx: int,oy: int,scroll: int,lh: int,ph: int,
  rule: VisualRule,thickness: int,c: uint,scratch: &Buf >> _): void
