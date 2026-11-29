staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

fun glyph_position_single_walk{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    table: !GposSingle,
    metadata: !GlyphMetadataOf(gm),
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    matches: &int >> _
): GlyphPositionStatus
