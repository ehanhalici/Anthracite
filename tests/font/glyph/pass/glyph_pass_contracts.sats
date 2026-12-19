staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "font/opentype/substitution/gsub_single_holder.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_single_lookup_holder.sats"
staload "font/opentype/substitution/gsub_single_contracts.sats"

fun pass_test_run{c:nat}(count: int(c)): GlyphRun(1)
fun pass_test_take(
    result: GlyphPassResult(1),
    visited: int,
    matches: int,
    errors: &Nat >> _
): GlyphRun(1)
fun pass_test_basic(): [ne:nat] int(ne)
fun pass_test_sparse(): [ne:nat] int(ne)
fun pass_test_stress(): [ne:nat] int(ne)
fun pass_test_font(path: string, font: SingleTestFont): [ne:nat] int(ne)
fun pass_font_run(b: !Buf, t: !GsubSingle, glyphs: int, input: int, output: int): [ne:nat] int(ne)
fun pass_font_lookup(
    b: !Buf,
    t: !OtSingleLookup,
    metadata: !GlyphMetadata,
    glyphs: int,
    input: int,
    output: int
): [ne:nat] int(ne)
fun pass_test_cached(): [ne:nat] int(ne)
fun pass_test_cache_stress(): [r:nat | r <= 1] int(r)
fun pass_test_large_lookup(): Buf
