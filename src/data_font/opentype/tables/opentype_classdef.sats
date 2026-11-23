staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
fun ot_classdef_parse(b: !Buf,span: OtSpan,glyphs: int): OtClassRead
(* The class of a glyph: 0 for a glyph outside the table. A validated table never yields a
   value outside 0..65535; if one is seen it is logged and answered as class 0, never ~1. *)
fun ot_classdef_value(b: !Buf,classes: OtClassInfo,glyph: int): [r:int | r >= 0; r <= 65535] int(r)
