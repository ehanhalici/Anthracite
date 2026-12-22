staload "foundation/arith.sats"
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

fun glyph_position_lookup_graph_empty():<> GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_enter(
    lookup: natLte(65535),
    node: GlyphLinkId
):<> GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_frame(
    old: GlyphPositionLookupGraphFrame,
    step: GlyphPositionLookupGraphStep
):<> GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_missing():<> GlyphPositionLookupGraphFrame
(* False for the state of the frame answered for a depth outside the stack. *)
fun glyph_position_lookup_graph_frame_present(state: GlyphPositionLookupGraphState):<> bool
(* The frame after its action at index, the cursor's own value: the cursor moves to index + 1. *)
fun glyph_position_lookup_graph_action{i:nat | i < 65535}(
    old: GlyphPositionLookupGraphFrame,
    index: int(i)
):<> GlyphPositionLookupGraphFrame
(* The one gate of a plain index (a lookup id, a sequence, a depth) below a proven bound n: the index, or ~1
   when it is negative or not below n. *)
fun glyph_position_index_below{n:nat}(n: int(n), index: Nat):<> [k:int | ~1 <= k; k < n] int(k)
(* The stack starts with min(maximum, 64) frames. *)
fun glyph_position_lookup_graph_stack_make{m:pos | m <= SZ_MAX}(
    maximum: int(m)
):<1> GlyphPositionLookupGraphStack

(* A depth outside the stack is reported: get answers the GraphMissing frame (a flat record, no box; read on every
   nested lookup step) and set false; nothing is read or written then. *)
fun glyph_position_lookup_graph_stack_get(
    stack: !GlyphPositionLookupGraphStack,
    index: Nat
):<> GlyphPositionLookupGraphFrame
fun glyph_position_lookup_graph_stack_set(
    stack: !GlyphPositionLookupGraphStack,
    index: Nat,
    value: GlyphPositionLookupGraphFrame
):<!wrt> bool
fun glyph_position_lookup_graph_stack_dispose(stack: GlyphPositionLookupGraphStack):<1> void
fun glyph_position_lookup_graph_stack_reserve(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    needed: Nat
):<1> GlyphPositionStatus
fun glyph_position_lookup_graph_capacity(
    lookups: Nat,
    meta: &GlyphRunMeta,
    limits: OtContextLimits
):<1> GlyphPositionLookupGraphCapacity
fun glyph_position_lookup_graph_map_make{l,w:nat | l <= SZ_MAX; w <= SZ_MAX}(
    lookups: int(l),
    used: int(w),
    cells: Sz
):<1> GlyphPositionLookupGraphMap
fun glyph_position_lookup_graph_map_dispose(map: GlyphPositionLookupGraphMap):<1> void
fun glyph_position_lookup_graph_map_build{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    map: !GlyphPositionLookupGraphMap
):<1> GlyphPositionStatus
fun glyph_position_lookup_graph_map_node(
    map: !GlyphPositionLookupGraphMap,
    lookup: natLte(65535),
    node: GlyphLinkId,
    sequence: Nat
):<> GlyphLinkId
(* Mark (lookup,node) active: false when it is outside the map or already active (a cycle). *)
fun glyph_position_lookup_graph_map_enter(
    map: !GlyphPositionLookupGraphMap,
    lookup: natLte(65535),
    node: GlyphLinkId
):<!wrt> bool
(* Clear the mark: false when (lookup,node) is outside the map. *)
fun glyph_position_lookup_graph_map_leave(
    map: !GlyphPositionLookupGraphMap,
    lookup: natLte(65535),
    node: GlyphLinkId
):<!wrt> bool

(* Vacant is only the transient placeholder of an array_exch loan; it has no header and is reported as vacant. *)
typedef GlyphPositionLookupGraphHeader = @{
    vacant = bool,
    header = OtLookupInfo(2)
}

fun glyph_position_lookup_graph_header{gp:nat}(
    entry: !OtPositionGraphEntry(gp)
):<> GlyphPositionLookupGraphHeader

fun glyph_position_lookup_graph_validate{gp:nat}{gm:nat}(
    graph: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
):<1> GlyphPositionStatus
fun glyph_position_lookup_graph_parents{n:nat}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    parents: !GlyphPositionParents(n)
):<1> GlyphPositionStatus
fun glyph_position_lookup_graph_parent{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayloadOf(m),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphMarkParent
fun glyph_position_lookup_graph_direct{nb:nat}{lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPairStep
fun glyph_position_lookup_graph_context{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entry: !OtPositionGraphEntry(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_step{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: natLte(65535),
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_completed(result: GlyphPairStep):<> GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_failed(
    status: GlyphPositionStatus,
    next: GlyphLinkId
):<> GlyphPositionLookupGraphStep
fun glyph_position_lookup_graph_window_status(status: GlyphWindowStatus):<> GlyphPositionStatus
fun glyph_position_lookup_graph_event_fault(
    status: GlyphPositionStatus
):<> GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_event_continue(depth: Sz):<> GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_event_done(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: Sz,
    result: GlyphPairStep
):<!wrt> GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_actions{nb:nat}(
    b: !BufN(nb),
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: Sz
):<1> GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_transition{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphEvent
fun glyph_position_lookup_graph_nested{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: natLte(65535),
    node: GlyphLinkId,
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPairStep
fun glyph_position_lookup_graph_walk{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: natLte(65535),
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionWalk
