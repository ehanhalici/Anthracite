staload "data_font/opentype/tables/opentype_types.sats"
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
    next: GlyphLinkId,
    matched: bool,
    insertion: GlyphContextInsertion
):<> GlyphSubstitutionStep
fun glyph_substitution_unchanged(next: GlyphLinkId):<> GlyphSubstitutionStep
fun glyph_substitution_fault(status: GlyphPassStatus):<> GlyphSubstitutionStep
fun glyph_substitution_edit_status(status: GlyphEditStatus):<> GlyphPassStatus

typedef GlyphSubstitutionEntryInfo = @{
    vacant = bool,
    header = OtLookupInfo(1)
}

fun glyph_substitution_entry_info{m:nat}(
    entry: !OtSubstitutionGraphEntryOf(m)
):<> GlyphSubstitutionEntryInfo
fun glyph_substitution_scalar{nb,im:nat | im <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntryOf(im),
    run: !GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: GlyphLinkId
):<1> GlyphSubstitutionStep
fun glyph_substitution_multiple{nb,im:nat | im <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntryOf(im),
    run: &GlyphRun(1) >> GlyphRun(1),
    node: GlyphLinkId,
    output: &Buf >> Buf,
    maximum: Nat,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep
fun glyph_substitution_ligature
    {nb,im:nat | im <= nb}
    {c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntryOf(im),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep
fun glyph_substitution_reverse{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntryOf(im),
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep
fun glyph_substitution_context{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntryOf(im),
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    options: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep
(* The one gate of a plain index (a lookup id into the n graph entries, a stack depth or size) below a proven
   bound n: the index, or ~1 when it is negative or not below n. *)
fun glyph_substitution_index_below{n:nat}(
    count: int(n),
    index: Nat
):<> [k:int | ~1 <= k; k < n] int(k)
(* True when lookup is a chain-context lookup none of whose subtables can open at the present glyph
   of current (ot_context_may_start_at): glyph_substitution_step there answers "unchanged", whatever the
   lookup flags, so a walk may pass the glyph without entering a frame. False in every other case. *)
fun glyph_substitution_context_closed{nb,im,n:nat | im <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, n, n),
    lookup: natLte(65535),
    current: GlyphView
):<1> bool
fun glyph_substitution_step
    {nb,im,n:nat | im <= nb}
    {c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, n, n),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    options: GlyphSubstitutionOptions,
    lookup: natLte(65535),
    node: GlyphLinkId,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    output: &Buf >> Buf,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    maximum: Nat,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep
