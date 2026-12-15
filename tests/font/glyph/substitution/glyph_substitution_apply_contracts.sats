staload "mem.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

(* A schedule run through the entry the application shapes with. *)
fun substitution_test_schedule{n:nat}(
    b: !Buf,
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, n),
    m: !GlyphMetadata,
    run: GlyphRun(1)
): GlyphSubstitutionStageResult
(* The same over the work left in remaining. *)
fun substitution_test_schedule_budget{n:nat}(
    b: !Buf,
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, n),
    m: !GlyphMetadata,
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult
(* One lookup as a schedule of one row. *)
fun substitution_test_lookup(
    b: !Buf,
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    lookup: int,
    selection: GlyphSelection
): GlyphPassResult(1)
fun substitution_test_lookup_budget(
    b: !Buf,
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    lookup: int,
    selection: GlyphSelection,
    remaining: &int >> int
): GlyphPassResult(1)
