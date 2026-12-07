staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_graph_types.sats"

fun glyph_position_lookup_graph_empty(): GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_enter(lookup: int, node: GlyphLinkId): GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_frame(
    old: GlyphPositionLookupGraphFrame,
    step: GlyphPositionLookupGraphStep
): GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_missing(): GlyphPositionLookupGraphFrame
(* False for the state of the frame answered for a depth outside the stack. *)
fun glyph_position_lookup_graph_frame_present(state: GlyphPositionLookupGraphState): bool
(* The frame after its action at index, the cursor's own value: the cursor moves to index + 1. *)
fun glyph_position_lookup_graph_action{i:nat | i < 65535}(
    old: GlyphPositionLookupGraphFrame,
    index: int(i)
): GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_stack_make(maximum: int): GlyphPositionLookupGraphStack

(* A depth outside the stack is reported: get answers the GraphMissing frame (a flat record, no box; read on every
   nested lookup step) and set false; nothing is read or written then. *)
fun glyph_position_lookup_graph_stack_get(
    stack: !GlyphPositionLookupGraphStack,
    index: int
): GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_stack_set(
    stack: !GlyphPositionLookupGraphStack,
    index: int,
    value: GlyphPositionLookupGraphFrame
): bool
fun glyph_position_lookup_graph_stack_dispose(stack: GlyphPositionLookupGraphStack): void
fun glyph_position_lookup_graph_stack_reserve(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    needed: int
): GlyphPositionStatus
fun glyph_position_lookup_graph_capacity(
    lookups: int,
    meta: &GlyphRunMeta,
    limits: OtContextLimits
): GlyphPositionLookupGraphCapacity
fun glyph_position_lookup_graph_map_make{l,w:nat}(
    lookups: int(l),
    used: int(w),
    cells: int
): GlyphPositionLookupGraphMap
fun glyph_position_lookup_graph_map_dispose(map: GlyphPositionLookupGraphMap): void
fun glyph_position_lookup_graph_map_build{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    map: !GlyphPositionLookupGraphMap
): GlyphPositionStatus
fun glyph_position_lookup_graph_map_node(
    map: !GlyphPositionLookupGraphMap,
    lookup: int,
    node: GlyphLinkId,
    sequence: int
): GlyphLinkId
(* Mark (lookup,node) active: false when it is outside the map or already active (a cycle). *)
fun glyph_position_lookup_graph_map_enter(
    map: !GlyphPositionLookupGraphMap,
    lookup: int,
    node: GlyphLinkId
): bool
(* Clear the mark: false when (lookup,node) is outside the map. *)
fun glyph_position_lookup_graph_map_leave(
    map: !GlyphPositionLookupGraphMap,
    lookup: int,
    node: GlyphLinkId
): bool
fun glyph_position_lookup_graph_check{gp:nat}{gm:nat}(
    graph: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta,
    lookup: int
): GlyphPositionStatus
fun glyph_position_lookup_graph_validate{gp:nat}{gm:nat}(
    graph: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
): GlyphPositionStatus
fun glyph_position_lookup_graph_parents{n:nat}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    parents: !GlyphPositionParents(n)
): GlyphPositionStatus
fun glyph_position_lookup_graph_parent{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayloadOf(m),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &int >> _
): GlyphMarkParent
fun glyph_position_lookup_graph_direct{nb:nat}{lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &int >> _
): GlyphPairStep
fun glyph_position_lookup_graph_context{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entry: !OtPositionGraphEntry(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> _
): GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_step{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: int,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    remaining: &int >> _
): GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_completed(result: GlyphPairStep): GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_failed(
    status: GlyphPositionStatus,
    next: GlyphLinkId
): GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_window_status(status: GlyphWindowStatus): GlyphPositionStatus
fun glyph_position_lookup_graph_event_fault(
    status: GlyphPositionStatus
): GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_event_continue(depth: int): GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_event_done(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: int,
    result: GlyphPairStep
): GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_actions{nb:nat}(
    b: !BufN(nb),
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: int
): GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_transition{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: int,
    remaining: &int >> _
): GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_nested{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: int,
    node: GlyphLinkId,
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    remaining: &int >> _
): GlyphPairStep
fun glyph_position_lookup_graph_walk{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: int,
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    remaining: &int >> _
): GlyphPositionWalk
fun glyph_position_lookup_graph_scratch{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: int,
    w: !GlyphContextWindow,
    capacity: GlyphPositionLookupGraphCapacity,
    matches: &int >> _
): GlyphPositionStatus
