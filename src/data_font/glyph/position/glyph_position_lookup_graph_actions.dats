#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

(* clamp: a stack of SZ_MAX frames cannot be held in memory; the depth stops there *)
fn deeper(depth: Sz):<> Sz = if depth < SZ_MAX_VALUE then depth + 1 else depth

fn pushed{i:nat | i < 65535}(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    depth: Sz,
    frame: GlyphPositionLookupGraphFrame,
    index: int(i),
    lookup: natLte(65535),
    node: GlyphLinkId
):<!wrt> GlyphPositionLookupGraphEvent =
    if not(glyph_position_lookup_graph_stack_set(
        stack,
        depth,
        glyph_position_lookup_graph_action(frame, index)
    ))
    then
        glyph_position_lookup_graph_event_fault(PositionReference())
    else let
        val next = deeper(depth)
    in
        if glyph_position_lookup_graph_stack_set(
            stack,
            next,
            glyph_position_lookup_graph_enter(lookup, node)
        )
        then
            glyph_position_lookup_graph_event_continue(next)
        else
            glyph_position_lookup_graph_event_fault(PositionReference())
    end

fn push{i:nat | i < 65535}(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    depth: Sz,
    frame: GlyphPositionLookupGraphFrame,
    index: int(i),
    lookup: natLte(65535),
    node: GlyphLinkId
):<1> GlyphPositionLookupGraphEvent =
    if node < 0 then
        glyph_position_lookup_graph_event_fault(PositionReference())
    else let
        val status = glyph_position_lookup_graph_stack_reserve(stack, depth + 2)
    in
        if not(glyph_position_ready(status)) then
            glyph_position_lookup_graph_event_fault(status)
        else
            pushed(stack, depth, frame, index, lookup, node)
    end

fn spent(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: Sz,
    frame: GlyphPositionLookupGraphFrame
):<!wrt> GlyphPositionLookupGraphEvent =
    glyph_position_lookup_graph_event_done(
        stack,
        map,
        depth,
        @{status = PositionReady(), next = frame.next, matched = frame.matched}
    )

fn acted{nb:nat}{n,i:nat | i < n}(
    b: !BufN(nb),
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: Sz,
    frame: GlyphPositionLookupGraphFrame,
    context: OtContextMatchOf(2, n),
    index: int(i)
):<1> GlyphPositionLookupGraphEvent =
    case+ ot_context_action_n(b, context, index) of
    | ~ContextActionOutside() => glyph_position_lookup_graph_event_fault(PositionContextAction())
    | ~ContextActionFound(action) => let
            val node =
                glyph_position_lookup_graph_map_node(map, frame.lookup, frame.node, action.position)
        in
            push(stack, depth, frame, index, action.lookup, node)
        end

(* The frame's action cursor against the opened match's action count: a spent cursor advances. *)
fn stepped{nb:nat}(
    b: !BufN(nb),
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: Sz,
    frame: GlyphPositionLookupGraphFrame
):<1> GlyphPositionLookupGraphEvent = let
    val context = frame.context
    and index = frame.action
in
    if index < context.actionCount then
        acted(b, stack, map, depth, frame, context, index)
    else
        spent(stack, map, depth, frame)
end

implement glyph_position_lookup_graph_actions(b, stack, map, depth) = let
    val frame = glyph_position_lookup_graph_stack_get(stack, depth)
in
    case+ frame.state of
    | GraphMissing() => glyph_position_lookup_graph_event_fault(PositionReference())
    | GraphEnter() => stepped(b, stack, map, depth, frame)
    | GraphActions() => stepped(b, stack, map, depth, frame)
end
