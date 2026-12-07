staload "mem.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"

(* Horizontal positioning recipes currently select global features only.
   Unsupported masked schedules are rejected, never treated as global. *)
fun glyph_position_schedule_apply{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraph,
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    direction: GlyphPositionDirection
): GlyphPositionStageResult
(* The same over a graph bound to the first gp bytes of its image (gp <= nb is the caller's fact): no
   comparison is made. *)
fun glyph_position_schedule_apply_bound{nb:nat}{gp:nat | gp <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    direction: GlyphPositionDirection
): GlyphPositionStageResult
