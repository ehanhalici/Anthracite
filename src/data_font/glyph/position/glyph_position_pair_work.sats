staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

typedef GlyphPairStep = @{
    status = GlyphPositionStatus,
    next = GlyphLinkId,
    matched = bool
}

fun glyph_position_pair_apply{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposPairsOf(m),
    s: !GlyphStorage(n),
    scale: GlyphScaleIn,
    cache: !GlyphPositionCache(n),
    first: GlyphNode(n),
    second: GlyphNode(n),
    core: &GlyphCore
):<1> GlyphPairStep
