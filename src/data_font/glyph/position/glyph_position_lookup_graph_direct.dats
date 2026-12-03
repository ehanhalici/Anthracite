#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

fun payload{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayload,
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    h: OtLookupInfo(2),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &int >> _
): GlyphPairStep = let
    val parent = glyph_position_lookup_graph_parent(b, p, m, s, meta, node, parents, remaining)
    val links = glyph_storage_links(s, node)
in
    if not(glyph_position_ready(parent.status)) then
        @{status = parent.status, next = links.next, matched = false}
    else
        glyph_position_lookup_payload(
            b,
            p,
            m,
            s,
            meta,
            scale,
            c,
            h.flags,
            h.markSet,
            selection,
            d,
            node,
            parent.node
        )
end

(* The table at index z - left is the next one: left tables remain of the z. *)
fun tables{nb:nat}{n,z,f:nat | f <= z}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    b: !BufN(nb),
    t: !OtPositionTables(z, z),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    h: OtLookupInfo(2),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &int >> _
): GlyphPairStep = let
    val+ OtPositionTables(pf, gc | rows, z, filled) = t
    val links = glyph_storage_links(s, node)
in
    if left = 0 then
        @{status = PositionReady(), next = links.next, matched = false}
    else if ile(remaining, 0) then
        @{status = PositionCapacity(), next = links.next, matched = false}
    else let
        val () = remaining := isub(remaining, 1)
        val index = z - left
        var loan: OtPositionPayload = PositionPayloadVacant()
        val () = array_exch_at<OtPositionPayload>(!rows, i2sz(index), loan)
        val result =
            payload(b, loan, m, s, meta, scale, c, h, selection, d, node, parents, remaining)
        val () = array_exch_at<OtPositionPayload>(!rows, i2sz(index), loan)
        val () = ot_position_payload_dispose(loan)
    in
        if result.matched orelse not(glyph_position_ready(result.status)) then
            result
        else
            tables(left - 1, b, t, m, s, meta, scale, c, h, selection, d, node, parents, remaining)
    end
end

implement glyph_position_lookup_graph_direct(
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
) = let
    val+ OtPositionLookup(h, a, glyphs, tables0) = t
    var core: GlyphCore = glyph_storage_core(s, node)
    val links = glyph_storage_links(s, node)
in
    if not(glyph_position_eligible(b, m, h.flags, h.markSet, selection, core)) then
        @{status = PositionReady(), next = links.next, matched = false}
    else let
        val+ OtPositionTables(pf, gc | rows, z, filled) = tables0
    in
        tables(z, b, tables0, m, s, meta, scale, c, h, selection, d, node, parents, remaining)
    end
end
