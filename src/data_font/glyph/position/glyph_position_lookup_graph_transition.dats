#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"

fun dispatched(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: int,
    frame: GlyphPositionLookupGraphFrame,
    step: GlyphPositionLookupGraphStep
): GlyphPositionLookupGraphEvent =
    if not(glyph_position_ready(step.status)) then
        glyph_position_lookup_graph_event_fault(step.status)
    else
        case+ step.kind of
        | GraphCompleted() => glyph_position_lookup_graph_event_done(
                stack,
                map,
                depth,
                @{status = step.status, next = step.next, matched = step.matched}
            )
        | GraphNested() =>
            if glyph_position_lookup_graph_stack_set(
                stack,
                depth,
                glyph_position_lookup_graph_frame(frame, step)
            )
            then
                glyph_position_lookup_graph_event_continue(depth)
            else
                glyph_position_lookup_graph_event_fault(PositionReference())

fun guarded{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraph,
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
    frame: GlyphPositionLookupGraphFrame,
    at: GlyphNode(n),
    remaining: &int >> _
): GlyphPositionLookupGraphEvent = let

in
    if not(glyph_position_lookup_graph_map_enter(map, frame.lookup, frame.node)) then
        glyph_position_lookup_graph_event_fault(PositionReference())
    else let
        val step = glyph_position_lookup_graph_step(
            b,
            g,
            m,
            s,
            meta,
            scale,
            c,
            selection,
            d,
            frame.lookup,
            at,
            parents,
            w,
            remaining
        )
    in
        dispatched(stack, map, depth, frame, step)
    end
end

fun entered{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraph,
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
    frame: GlyphPositionLookupGraphFrame,
    remaining: &int >> _
): GlyphPositionLookupGraphEvent = let
    val+ OtPositionGraph(font, glyphs, limits, t) = g
    val+ OtPositionGraphEntries(pf, gc | rows, count, filled) = t
in
    if ilt(frame.lookup, 0) orelse ige(frame.lookup, count) then
        glyph_position_lookup_graph_event_fault(PositionReference())
    else
        case+ glyph_run_live(s, meta, frame.node) of
        | @{found = false, at = _} => glyph_position_lookup_graph_event_fault(PositionReference())
        | @{found = true, at = at} => guarded(
                b,
                g,
                m,
                s,
                meta,
                scale,
                c,
                selection,
                d,
                parents,
                w,
                stack,
                map,
                depth,
                frame,
                at,
                remaining
            )
end

fun routed{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraph,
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
    frame: GlyphPositionLookupGraphFrame,
    remaining: &int >> _
): GlyphPositionLookupGraphEvent =
    case+ frame.state of
    | GraphEnter() => entered(
            b,
            g,
            m,
            s,
            meta,
            scale,
            c,
            selection,
            d,
            parents,
            w,
            stack,
            map,
            depth,
            frame,
            remaining
        )
    | GraphActions() => glyph_position_lookup_graph_actions(b, stack, map, depth)

implement glyph_position_lookup_graph_transition(
    b,
    g,
    m,
    s,
    meta,
    scale,
    c,
    selection,
    d,
    parents,
    w,
    stack,
    map,
    depth,
    remaining
) =
    case+ glyph_position_lookup_graph_stack_get(stack, depth) of
    | @{found = false, frame = _} => glyph_position_lookup_graph_event_fault(PositionReference())
    | @{found = true, frame = frame} => routed(
            b,
            g,
            m,
            s,
            meta,
            scale,
            c,
            selection,
            d,
            parents,
            w,
            stack,
            map,
            depth,
            frame,
            remaining
        )
