staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"

fun glyph_pass_lookup_check{gm:nat}(
    lookup: !OtSingleLookup,
    metadata: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
): GlyphPassStatus
fun glyph_pass_lookup_walk{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtSingleLookup,
    metadata: !GlyphMetadataOf(gm),
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection
): GlyphPassWalk
