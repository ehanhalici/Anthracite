staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"

fun glyph_substitution_done(
    status: GlyphPassStatus,
    next: int,
    matched: bool,
    insertion: GlyphContextInsertion
): GlyphSubstitutionStep
fun glyph_substitution_unchanged(next: int): GlyphSubstitutionStep
fun glyph_substitution_fault(status: GlyphPassStatus): GlyphSubstitutionStep
fun glyph_substitution_edit_status(status: GlyphEditStatus): GlyphPassStatus

typedef GlyphSubstitutionEntryInfo = @{
    vacant = bool,
    header = OtLookupInfo(1)
}

fun glyph_substitution_entry_info(entry: !OtSubstitutionGraphEntry): GlyphSubstitutionEntryInfo
fun glyph_substitution_scalar{nb:nat}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntry,
    run: !GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: int
): GlyphSubstitutionStep
fun glyph_substitution_multiple{nb:nat}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntry,
    run: &GlyphRun(1) >> GlyphRun(1),
    node: int,
    output: &Buf >> Buf,
    maximum: int,
    remaining: &int >> int
): GlyphSubstitutionStep
fun glyph_substitution_ligature{nb:nat}{c,d:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntry,
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: int,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    remaining: &int >> int
): GlyphSubstitutionStep
fun glyph_substitution_reverse{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntry,
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: int,
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphSubstitutionStep
fun glyph_substitution_context{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntry,
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: int,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    remaining: &int >> int
): GlyphSubstitutionStep
(* True when lookup is a chain-context lookup none of whose subtables can open at the present glyph
   of current (ot_context_may_start): glyph_substitution_step there answers "unchanged", whatever the
   lookup flags, so a walk may pass the glyph without entering a frame. False in every other case. *)
fun glyph_substitution_context_closed{nb:nat}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    lookup: int,
    current: GlyphView
): bool
fun glyph_substitution_step{nb:nat}{c,d:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    options: GlyphSubstitutionOptions,
    lookup: int,
    node: int,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    output: &Buf >> Buf,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    weights: !BufN(d),
    maximum: int,
    remaining: &int >> int
): GlyphSubstitutionStep
