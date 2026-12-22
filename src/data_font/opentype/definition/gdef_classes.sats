staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"

fun gdef_classes_parse(b: !Buf, header: GdefHeaderInfo, glyphs: OtGlyphCount):<1> GdefClassRead
fun gdef_glyph_kind_of(code: natLte(65535)):<> GdefGlyphKind
(* Over the image: the header children proven inside it while GDEF is parsed. *)
fun gdef_classes_parse_n{n:nat}(
    b: !BufN(n),
    header: GdefHeaderInfoOf(n),
    glyphs: OtGlyphCount
):<1> GdefClassReadOf(n)
(* Read over an image of at least the m bytes the definitions are bound to. *)
fun gdef_glyph_kind_n{n,m:nat | m <= n}(
    b: !BufN(n),
    metadata: &GdefClassMetadataOf(m),
    glyph: natLte(65535)
):<1> GdefGlyphKind
(* Mark attachment class of a glyph: 0 when none is defined; never negative (no ~1 sentinel). *)
fun gdef_mark_attachment_n{n,m:nat | m <= n}(
    b: !BufN(n),
    metadata: &GdefClassMetadataOf(m),
    glyph: natLte(65535)
):<1> [r:int | r >= 0; r <= 65535] int(r)
