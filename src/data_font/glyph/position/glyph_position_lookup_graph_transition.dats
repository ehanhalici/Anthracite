#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

fn dispatched(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    depth: Sz,
    frame: GlyphPositionLookupGraphFrame,
    step: GlyphPositionLookupGraphStep
):<!wrt> GlyphPositionLookupGraphEvent =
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

fn guarded{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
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
    frame: GlyphPositionLookupGraphFrame,
    at: GlyphNode(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphEvent = let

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

fn entered{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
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
    frame: GlyphPositionLookupGraphFrame,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphEvent = let
    val+ OtPositionGraphAt(font, glyphs, limits, t) = g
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

fn routed{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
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
    frame: GlyphPositionLookupGraphFrame,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphEvent =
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
    | GraphMissing() => glyph_position_lookup_graph_event_fault(PositionReference())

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
) = let
    val frame = glyph_position_lookup_graph_stack_get(stack, depth)
in
    routed(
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
end
