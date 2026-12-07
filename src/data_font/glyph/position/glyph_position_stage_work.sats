staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_workspace_types.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"

fun glyph_position_stage_check{gp:nat}{gm:nat}(
    graph: !OtPositionGraphOf(gp),
    metadata: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
): GlyphPositionStatus
fun glyph_position_stage_walk{nb:nat}{gp:nat | gp <= nb}{n,c,q:nat | 4 * q <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    graph: !OtPositionGraphOf(gp),
    ids: !BufN(c),
    count: int(q),
    selection: GlyphSelection,
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    d: GlyphPositionDirection,
    w: !GlyphContextWindow,
    workspace: !GlyphPositionLookupWorkspace(n),
    remaining: &int >> int,
    matches: &int >> int
): GlyphPositionStatus
