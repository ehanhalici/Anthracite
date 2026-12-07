staload "mem.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/glyph/core/glyph_expansion_types.sats"

fun glyph_expansion_make{n:nat}(count: int(n)): GlyphExpansionPlan(n, 0)
fun glyph_expansion_append{n,i:nat | i < n}(
    plan: GlyphExpansionPlan(n, i),
    entry: GlyphExpansion
): GlyphExpansionPlan(n, i + 1)
fun glyph_expansion_get{n,i:nat | i < n}(
    plan: !GlyphExpansionPlan(n, n),
    index: int(i)
): GlyphExpansion
fun glyph_expansion_dispose{n,i:nat}(plan: GlyphExpansionPlan(n, i)): void
fun glyph_expansion_replace{nb:nat}{n:nat}(
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: int,
    b: !BufN(nb),
    view: GsubSequenceView
): GlyphMetaOutcome
fun glyph_expansion_read{nb,lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtSequenceLookupOf(2, lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection
): GlyphExpansionRead
fun glyph_expansion_commit{nb:nat}{n,p:nat}(
    b: !BufN(nb),
    plan: !GlyphExpansionPlan(p, p),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta
): GlyphMetaOutcome
fun glyph_expansion_execute{nb:nat}{n:nat}(
    b: !BufN(nb),
    plan: GlyphExpansionPlan(n, n),
    run: GlyphRun(1)
): GlyphPassResult(1)
