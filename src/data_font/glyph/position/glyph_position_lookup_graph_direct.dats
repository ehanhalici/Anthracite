#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/position/gpos_image_bind.sats"

fun payload{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayloadOf(m),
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
fun tables{nb:nat}{m:nat | m <= nb}{n,z,f:nat | f <= z}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    b: !BufN(nb),
    t: !OtPositionTables(m, z, z),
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
        var loan: OtPositionPayloadOf(m) = PositionPayloadVacant()
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(index), loan)
        val result =
            payload(b, loan, m, s, meta, scale, c, h, selection, d, node, parents, remaining)
        val () = array_exch_at<OtPositionPayloadOf(m)>(!rows, i2sz(index), loan)
        val () = ot_position_payload_dispose(loan)
    in
        if result.matched orelse not(glyph_position_ready(result.status)) then
            result
        else
            tables(left - 1, b, t, m, s, meta, scale, c, h, selection, d, node, parents, remaining)
    end
end

fun direct_at{nb:nat}{lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &int >> _
): GlyphPairStep = let
    val+ OtPositionLookupAt(h, a, glyphs, tables0) = t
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

(* The lookup was bound to the first lm bytes of its image: the one comparison of the lookup query. *)
fun checked{nb:nat}{lm:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lm: int(lm),
    t: !OtPositionLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    parents: !GlyphPositionParents(n),
    remaining: &int >> _
): GlyphPairStep =
    if gpos_image_fits(b, lm) then
        direct_at(b, t, m, s, meta, scale, c, selection, d, node, parents, remaining)
    else let
        val () = gpos_image_refused()
        val links = glyph_storage_links(s, node)
    in
        @{status = PositionReference(), next = links.next, matched = false}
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
    val+ OtPositionLookup(lm, inner) = t
in
    checked(b, lm, inner, m, s, meta, scale, c, selection, d, node, parents, remaining)
end
