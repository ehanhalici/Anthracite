#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

fn entry{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    e: !OtPositionGraphEntry(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphStep =
    case+ e of
    | PositionGraphVacant() => glyph_position_lookup_graph_failed(PositionReference(), ~1)
    | PositionGraphDirect(t) => glyph_position_lookup_graph_completed(glyph_position_lookup_graph_direct(
            b,
            t,
            m,
            s,
            meta,
            scale,
            c,
            selection,
            d,
            node,
            parents,
            remaining
        ))
    | PositionGraphContext(h, t) =>
        glyph_position_lookup_graph_context(b, e, m, s, meta, selection, node, w, remaining)

fn applied{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    l: int,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphStep = let
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, count, filled) = entries
    val k = airlock_int(l)
in
    if k < 0 then
        glyph_position_lookup_graph_failed(PositionReference(), ~1)
    else if k >= count then
        glyph_position_lookup_graph_failed(PositionReference(), ~1)
    else let
        val steps = remaining
    in
        if steps <= 0 then
            glyph_position_lookup_graph_failed(PositionCapacity(), ~1)
        else let
            val () = remaining := steps - 1
            var loan: OtPositionGraphEntry(gp) = PositionGraphVacant()
            val () = array_exch_at<OtPositionGraphEntry(gp)>(!rows, i2sz(k), loan)
            val result =
                entry(b, loan, m, s, meta, scale, c, selection, d, node, parents, w, remaining)
            val () = array_exch_at<OtPositionGraphEntry(gp)>(!rows, i2sz(k), loan)
            val () = ot_position_graph_entry_dispose(loan)
        in
            result
        end
    end
end

implement glyph_position_lookup_graph_step(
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
    remaining
) = applied(b, g, m, s, meta, scale, c, selection, d, lookup, node, parents, w, remaining)
