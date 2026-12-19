staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

fun glyph_position_filter_check{gm:nat}(
    metadata: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta,
    glyphs: int,
    flags: OtLookupFlags,
    set: int
):<1> GlyphPositionStatus
fun glyph_position_eligible{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(gm),
    flags: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    core: &GlyphCore
):<1> bool
