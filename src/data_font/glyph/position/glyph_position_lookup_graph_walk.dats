#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

(* One node's contribution to the match count: 1 when its lookup applied, else 0. *)
fn contribution(step: GlyphPairStep):<> GlyphBit = if step.matched then 1 else 0

(* Every node visited takes at most one from the unmatched count, which starts at live and is never below the
   hops left; the match count is live - unmatched, so no counter is ever incremented. A walk that fails reports
   no matches. *)
fun walk
    {nb:nat}
    {gp:nat | gp <= nb}
    {n,live,u,f:nat | f <= u; u <= live; live <= SZ_MAX}
    {gm:nat | gm <= nb}
    .<f>.
(
    live: int(live),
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
    lookup: natLte(65535),
    node: GlyphLinkId,
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    map: !GlyphPositionLookupGraphMap,
    remaining: &WorkLeft >> WorkLeft,
    unmatched: int(u)
):<1> GlyphPositionWalk =
    if node = ~1 then
        @{status = PositionReady(), matches = live - unmatched}
    else if left = 0 then
        @{status = PositionReference(), matches = 0}
    else if ige(node, meta.used) then
        @{status = PositionReference(), matches = 0}
    else let
        val step = glyph_position_lookup_graph_nested(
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
        )
    in
        if not(glyph_position_ready(step.status)) then
            @{status = step.status, matches = 0}
        else
            walk(
                live,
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
                lookup,
                step.next,
                parents,
                w,
                stack,
                map,
                remaining,
                unmatched - contribution(step)
            )
    end

implement glyph_position_lookup_graph_walk(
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
    parents,
    w,
    stack,
    map,
    remaining
) = let
    val live = meta.live
in
    walk(
        live,
        live,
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
        meta.head,
        parents,
        w,
        stack,
        map,
        remaining,
        live
    )
end
