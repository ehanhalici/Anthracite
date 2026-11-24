staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
fun ot_classdef_parse(b: !Buf,span: OtSpan,glyphs: int): OtClassRead
(* Over the indexed image: a span proven inside it is parsed with no read check. *)
fun ot_classdef_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n),span: OtSpanAt(o,l),glyphs: int): OtClassRead
(* The class of a glyph: 0 for a glyph outside the table. A validated table never yields a
   value outside 0..65535; if one is seen it is logged and answered as class 0, never ~1.
   The stored descriptor is bound to the image once per query. *)
fun ot_classdef_value_n{n:nat}(b: !BufN(n),classes: OtClassInfo,glyph: int): [r:int | r >= 0; r <= 65535] int(r)
