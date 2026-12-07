staload "mem.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_engine_types.sats"

(* One scratch run and one workspace cover the entire script schedule.
   The font-scoped immutable graph is borrowed, never cloned/reparsed. *)
fun glyph_substitution_schedule_apply{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1)
): GlyphSubstitutionStageResult
(* Same stage over the face's kept workspace: created on first use, reset on every call, released by the owner. *)
fun glyph_substitution_schedule_slot{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot
): GlyphSubstitutionStageResult
(* The same over a graph bound to the first im bytes of its image (im <= nb is the caller's fact): no
   comparison is made. *)
fun glyph_substitution_schedule_slot_bound{nb,im:nat | im <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    s: !OtShapeSchedule(1, sq),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot
): GlyphSubstitutionStageResult
fun glyph_substitution_slot_open_of{im:nat}(g: !OtSubstitutionGraphOf(im)): GlyphSubstitutionSlot
(* The face-build slot: holds the workspace the limits call for; stays empty (filled on first use) when it cannot be made. *)
fun glyph_substitution_slot_open(g: !OtSubstitutionGraph): GlyphSubstitutionSlot
fun glyph_substitution_slot_dispose(slot: GlyphSubstitutionSlot): void
fun glyph_substitution_schedule_budget{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult
