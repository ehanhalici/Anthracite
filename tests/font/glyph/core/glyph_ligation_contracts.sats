staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "font/opentype/substitution/gsub_ligatures_holder.sats"

fun ligation_test_metadata_bytes(): Buf
fun ligation_test_flags(code: int): OtLookupFlags
fun ligation_test_metadata(b: !Buf): GlyphMetadata
fun ligation_test_table(first: int, second: int, output: int): Buf
fun ligation_test_parse(b: !Buf): GsubLigatures
fun ligation_test_run(s: string, errors: &Nat >> _): GlyphRun(1)
fun ligation_test_applied(
    run: GlyphRun(1),
    b: !Buf,
    metadata: !GlyphMetadata,
    flags: int,
    errors: &Nat >> _
): GlyphRun(1)
fun ligation_test_basic(): [ne:nat] int(ne)
fun ligation_test_associations(): [ne:nat] int(ne)
fun ligation_test_masks(): [ne:nat] int(ne)
fun ligation_test_cache(): [ne:nat] int(ne)
fun ligation_test_fonts(latin: string, arabic: string): [ne:nat] int(ne)
