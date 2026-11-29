staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

fun substitution_engine_fixture(first: string, second: string, third: string): Buf
fun substitution_engine_parse(b: !Buf): OtSubstitutionGraph
fun substitution_engine_take(
    result: GlyphPassResult(1),
    matches: int,
    errors: &Nat >> _
): GlyphRun(1)
fun substitution_engine_encodings(): [ne:nat] int(ne)
fun substitution_engine_mutations(): [ne:nat] int(ne)
fun substitution_engine_rollback(): [ne:nat] int(ne)
fun substitution_engine_priority(): [ne:nat] int(ne)
fun substitution_engine_stress(): [ne:nat] int(ne)
