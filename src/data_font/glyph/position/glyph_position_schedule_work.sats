staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "mem.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_workspace_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_graph_types.sats"

fun glyph_position_schedule_check{gp:nat}{sq:nat}{gm:nat}(
    g: !OtPositionGraphOf(gp),
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
):<1> GlyphPositionStatus
fun glyph_position_schedule_walk{nb:nat}{gp:nat | gp <= nb}{n:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    schedule: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    d: GlyphPositionDirection,
    w: !GlyphContextWindow,
    workspace: !GlyphPositionLookupWorkspace(n),
    remaining: &WorkLeft >> WorkLeft,
    matches: &Sz >> Sz
):<1> GlyphPositionStatus
fun glyph_position_schedule_execute{nb:nat}{gp:nat | gp <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    d: GlyphPositionDirection,
    w: !GlyphContextWindow,
    capacity: GlyphPositionLookupGraphCapacity
):<1> GlyphPositionStageResult
