#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

(* Every step spends one unit of remaining: the budget is the measure. *)
fun walk{nb:nat}{gp:nat | gp <= nb}{n,f:nat}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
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
):<1> GlyphPairStep =
    if left = 0 then
        @{status = PositionCapacity(), next = ~1, matched = false}
    else let
        val steps = remaining
    in
        if steps <= 0 then
            @{status = PositionCapacity(), next = ~1, matched = false}
        else let
            val () = remaining := steps - 1
            val event = glyph_position_lookup_graph_transition(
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
            )
        in
            case+ event.kind of
            | GraphReturned() => event.result
            | GraphFault() => event.result
            | GraphContinue() => walk(
                    left - 1,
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
                    event.depth,
                    remaining
                )
        end
    end

implement glyph_position_lookup_graph_nested(
    b,
    g,
    m,
    s,
    meta,
    scale,
    c,
    selection,
    d,
    lookup,
    node,
    parents,
    w,
    stack,
    map,
    remaining
) = let
    val ok = glyph_position_lookup_graph_stack_set(
        stack,
        0,
        glyph_position_lookup_graph_enter(lookup, node)
    )
    val budget = remaining
in
    if not(ok) then
        @{status = PositionReference(), next = ~1, matched = false}
    else
        walk(budget, b, g, m, s, meta, scale, c, selection, d, parents, w, stack, map, 0, remaining)
end
