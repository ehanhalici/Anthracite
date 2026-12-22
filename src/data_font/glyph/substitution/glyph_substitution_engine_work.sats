staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "mem.sats"
staload "data_font/glyph/substitution/glyph_substitution_stack_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_engine_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"

fun glyph_substitution_enter{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    options: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    depth: Sz,
    generation: &Sz >> Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent
fun glyph_substitution_actions{nb:nat}(
    b: !BufN(nb),
    run: !GlyphRun(1),
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    depth: Sz,
    generation: Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent
(* The frame at depth of the workspace stack. *)
fun glyph_substitution_frame_at(
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    depth: Sz
):<> GlyphSubstitutionFrame
fun glyph_substitution_next(
    run: !GlyphRun(1),
    node: GlyphLinkId,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextNode
fun glyph_substitution_ready(status: GlyphPassStatus):<> bool
fun glyph_substitution_validate_graph{im,en,gm:nat}(
    font: FaceId,
    glyphs: natLte(65535),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1)
):<1> GlyphPassStatus
fun glyph_substitution_traversal{im,en:nat}(
    entries: !OtSubstitutionGraphEntries(im, en, en),
    lookup: natLte(65535)
):<1> GlyphSubstitutionTraversal
fun glyph_substitution_capacity(
    run: !GlyphRun(1),
    limits: OtContextLimits
):<1> GlyphSubstitutionCapacity
fun glyph_substitution_capacity_for(limits: OtContextLimits):<1> GlyphSubstitutionCapacity
fun glyph_substitution_workspace_make(
    limits: OtContextLimits,
    capacity: GlyphSubstitutionCapacity
):<1> GlyphSubstitutionWorkspaceRead
fun glyph_substitution_workspace_dispose(w: GlyphSubstitutionWorkspace):<1> void
fun glyph_substitution_workspace_reset(
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace
):<1> void
fun glyph_substitution_event_fault(status: GlyphPassStatus):<> GlyphSubstitutionEvent
fun glyph_substitution_event_continue(depth: Sz):<> GlyphSubstitutionEvent
fun glyph_substitution_event_done(
    depth: Sz,
    next: GlyphLinkId,
    matched: bool
):<> GlyphSubstitutionEvent
fun glyph_substitution_transition{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    options: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    depth: Sz,
    generation: &Sz >> Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent
fun glyph_substitution_nested{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    lookup: natLte(65535),
    node: GlyphLinkId,
    options: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    generation: &Sz >> Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent
fun glyph_substitution_walk{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    lookup: natLte(65535),
    options: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionCounts
