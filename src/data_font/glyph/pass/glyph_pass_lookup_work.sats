staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"

fun glyph_pass_lookup_check{lm,gm:nat}(
    lookup: !OtSingleLookupOf(lm),
    metadata: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
): GlyphPassStatus
fun glyph_pass_lookup_walk{nb,lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtSingleLookupOf(lm),
    metadata: !GlyphMetadataOf(gm),
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection
): GlyphPassWalk
