#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"

fun pushed(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    depth: int,
    frame: GlyphPositionLookupGraphFrame,
    lookup: int,
    node: GlyphLinkId
): GlyphPositionLookupGraphEvent =
    if not(glyph_position_lookup_graph_stack_set(
        stack,
        depth,
        glyph_position_lookup_graph_action(frame)
    ))
    then
        glyph_position_lookup_graph_event_fault(PositionReference())
    else if glyph_position_lookup_graph_stack_set(
        stack,
        iadd(depth, 1),
        glyph_position_lookup_graph_enter(lookup, node)
    )
    then
        glyph_position_lookup_graph_event_continue(iadd(depth, 1))
    else
        glyph_position_lookup_graph_event_fault(PositionReference())

fun push(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    depth: int,
    frame: GlyphPositionLookupGraphFrame,
    lookup: int,
    node: GlyphLinkId
): GlyphPositionLookupGraphEvent =
    if ilt(node, 0) then
        glyph_position_lookup_graph_event_fault(PositionReference())
    else let
        val status = glyph_position_lookup_graph_stack_reserve(stack, iadd(depth, 2))
    in
        if not(glyph_position_ready(status)) then
            glyph_position_lookup_graph_event_fault(status)
        else
            pushed(stack, depth, frame, lookup, node)
    end

fun spent(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: int,
    frame: GlyphPositionLookupGraphFrame
): GlyphPositionLookupGraphEvent =
    glyph_position_lookup_graph_event_done(
        stack,
        map,
        depth,
        @{status = PositionReady(), next = frame.next, matched = frame.matched}
    )

fun acted{nb:nat}(
    b: !BufN(nb),
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: int,
    frame: GlyphPositionLookupGraphFrame
): GlyphPositionLookupGraphEvent = let
    val context = frame.context
    and index = airlock_int(frame.action)
in
    if index >= 0 then (
        if index < context.actionCount then let

        in
            case+ ot_context_action_n(b, context, index) of
            | ~ContextActionOutside() =>
                glyph_position_lookup_graph_event_fault(PositionReference())
            | ~ContextActionFound(action) => let
                    val node = glyph_position_lookup_graph_map_node(
                        map,
                        frame.lookup,
                        frame.node,
                        action.position
                    )
                in
                    push(stack, depth, frame, action.lookup, node)
                end
        end else
            spent(stack, map, depth, frame)
    ) else
        spent(stack, map, depth, frame)
end

implement glyph_position_lookup_graph_actions(b, stack, map, depth) =
    case+ glyph_position_lookup_graph_stack_get(stack, depth) of
    | @{found = false, frame = _} => glyph_position_lookup_graph_event_fault(PositionReference())
    | @{found = true, frame = frame} => acted(b, stack, map, depth, frame)
