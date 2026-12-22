staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_sequence_lookup_holder.sats"

fun seq_test_fixture(): Buf
fun seq_test_metadata(b: !Buf, font: int, glyphs: int): GlyphMetadata
fun seq_test_table{kind:int}(b: !Buf, domain: GsubSequenceDomain(kind)): OtSequenceLookup(kind)
fun seq_test_nominal(glyphs: int, input: int, count: int, errors: &Nat >> _): GlyphRun(1)
fun seq_test_core(
    run: !GlyphRun(1),
    node: GlyphLinkId,
    glyph: int,
    source: int
): [r:nat | r <= 1] int(r)
fun seq_test_core_cluster(
    run: !GlyphRun(1),
    node: GlyphLinkId,
    glyph: int,
    source: int,
    cluster: int
): [r:nat | r <= 1] int(r)
fun seq_test_list(run: !GlyphRun(1), expected: string): [ne:nat] int(ne)
fun seq_test_cache(): [ne:nat] int(ne)
fun seq_test_multiple(): [ne:nat] int(ne)
fun seq_test_alternate(): [ne:nat] int(ne)
fun seq_test_filters(): [ne:nat] int(ne)
fun seq_test_rejections(): [ne:nat] int(ne)
fun seq_test_stress(): [ne:nat] int(ne)
fun seq_test_fonts(path: string): [ne:nat] int(ne)
fun seq_font_multiple(
    b: !Buf,
    t: !OtSequenceLookup(2),
    m: !GlyphMetadata,
    glyphs: int,
    input: int,
    oracle: !Buf,
    at: int,
    count: int
): [ne:nat] int(ne)
fun seq_font_alternate(
    b: !Buf,
    t: !OtSequenceLookup(3),
    m: !GlyphMetadata,
    glyphs: int,
    input: int,
    oracle: !Buf,
    at: int,
    count: int
): [ne:nat] int(ne)
