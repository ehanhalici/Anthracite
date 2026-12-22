staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "mem.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_engine_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage_types.sats"

fun glyph_substitution_schedule_check{im,en,sq:nat}{gm:nat}(
    font: FaceId,
    glyphs: natLte(65535),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1)
):<1> GlyphPassStatus
fun glyph_substitution_schedule_walk{nb,im,en:nat | im <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionCounts
(* The body of glyph_substitution_schedule_slot_bound over the work left in remaining: a schedule that runs out
   of it is answered as a capacity fault with the source run unchanged. *)
fun glyph_substitution_schedule_slot_budget{nb,im:nat | im <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    s: !OtShapeSchedule(1, sq),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStageResult
