staload "mem.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

(* The rows of a stage plan as a schedule, with the graph of the table it was planned over. *)
datavtype SubstitutionTestStage =
    {n:nat} SubstitutionTestStage of (OtSubstitutionGraph, OtShapeSchedule(1, n))

fun substitution_stage_fixture(last: string): Buf
fun substitution_stage_build(b: !Buf, m: !GlyphMetadata, features: string): SubstitutionTestStage
fun substitution_test_stage_dispose(stage: SubstitutionTestStage): void
fun substitution_stage_cases(): [ne:nat] int(ne)
