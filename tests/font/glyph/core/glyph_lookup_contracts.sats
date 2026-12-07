staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_single_lookup_holder.sats"

fun lookup_test_fixture(flags: int): Buf
fun lookup_test_metadata(b: !Buf, font: int, glyphs: int): GlyphMetadata
fun lookup_test_table(b: !Buf, glyphs: int): OtSingleLookup
fun lookup_test_glyphs(run: !GlyphRun(1), expected: string): [ne:nat] int(ne)
fun lookup_test_reject(
    result: GlyphPassResult(1),
    expected: GlyphPassStatus,
    errors: &Nat >> _
): GlyphRun(1)
fun lookup_test_filters(): [ne:nat] int(ne)
fun lookup_test_properties(): [ne:nat] int(ne)
fun lookup_test_references(): [ne:nat] int(ne)
fun lookup_test_capacity(): [ne:nat] int(ne)
fun lookup_test_neighbors(): [ne:nat] int(ne)
fun lookup_test_neighbor_sparse(): [ne:nat] int(ne)
fun lookup_test_neighbor_stress(): [ne:nat] int(ne)
fun lookup_test_neighbor_rejections(): [ne:nat] int(ne)
