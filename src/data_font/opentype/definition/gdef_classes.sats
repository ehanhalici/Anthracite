staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
fun gdef_classes_parse(b: !Buf,header: GdefHeaderInfo,glyphs: int): GdefClassRead
fun gdef_glyph_kind(b: !Buf,metadata: GdefClassMetadata,glyph: int): GdefGlyphKind
(* Mark attachment class of a glyph: 0 when none is defined; never negative (no ~1 sentinel). *)
fun gdef_mark_attachment(b: !Buf,metadata: GdefClassMetadata,glyph: int): [r:int | r >= 0; r <= 65535] int(r)
fun gdef_glyph_kind_of(code: int): GdefGlyphKind
(* The same while GDEF is parsed over the image (children proven inside it). *)
fun gdef_classes_parse_n{n:nat}(b: !BufN(n),header: GdefHeaderInfoOf(n),glyphs: int): GdefClassRead
fun gdef_glyph_kind_n{n:nat}(b: !BufN(n),metadata: GdefClassMetadata,glyph: int): GdefGlyphKind
fun gdef_mark_attachment_n{n:nat}(b: !BufN(n),metadata: GdefClassMetadata,glyph: int): [r:int | r >= 0; r <= 65535] int(r)
