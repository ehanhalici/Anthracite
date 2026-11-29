#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"

implement glyph_position_lookup_graph_event_fault(status) =
    @{kind = GraphFault(), depth = 0, result = @{status = status, next = ~1, matched = false}}

implement glyph_position_lookup_graph_event_continue(depth) =
    @{
        kind = GraphContinue(),
        depth = depth,
        result = @{status = PositionReady(), next = ~1, matched = false}
    }

fun cleared(
    stack: !GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: int,
    result: GlyphPairStep
): GlyphPositionLookupGraphEvent =
    case+ glyph_position_lookup_graph_stack_get(stack, depth) of
    | @{found = false, frame = _} => glyph_position_lookup_graph_event_fault(PositionReference())
    | @{found = true, frame = frame} =>
        if not(glyph_position_lookup_graph_map_leave(map, frame.lookup, frame.node)) then
            glyph_position_lookup_graph_event_fault(PositionReference())
        else if ieq(depth, 0) then
            @{kind = GraphReturned(), depth = 0, result = result}
        else
            glyph_position_lookup_graph_event_continue(isub(depth, 1))

implement glyph_position_lookup_graph_event_done(stack, map, depth, result) =
    cleared(stack, map, depth, result)
