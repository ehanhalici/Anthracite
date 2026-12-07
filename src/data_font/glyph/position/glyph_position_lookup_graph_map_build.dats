#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"

(* Vacant is only the transient placeholder of an array_exch loan; it has no header and is reported as vacant. *)
typedef GraphHeader = @{
    vacant = bool,
    header = OtLookupInfo(2)
}

fun header{gp:nat}(entry: !OtPositionGraphEntry(gp)): GraphHeader =
    case+ entry of
    | PositionGraphDirect(t) => let
            val+ OtPositionLookupAt(h, a, glyphs, tables) = t
        in
            @{vacant = false, header = h}
        end
    | PositionGraphContext(h, t) => @{vacant = false, header = h}
    | PositionGraphVacant() => @{
            vacant = true,
            header = @{
                span = @{offset = 0, length = 0},
                action = PosSingle(),
                flags = @{
                    rtl = false,
                    ignoreBase = false,
                    ignoreLigature = false,
                    ignoreMarks = false,
                    useMarkSet = false,
                    attachment = 0
                },
                count = 0,
                markSet = 0
            }
        }

typedef GraphRank(w:int) = GlyphPositionLookupGraphRank(w)
typedef GraphCount(w:int) = GlyphPositionLookupGraphCount(w)

(* The kept node goes to slot rank of its row (rank is the count of kept nodes so far); a row that is full is
   reported (false), never written. *)
fun ranking{c,w,o,i:nat | o + w <= c; i < w}{la,lb:addr}(
    nodes: !arrayptr(GlyphLinkId, la, c),
    ranks: !arrayptr(GraphRank(w), lb, c),
    o: int(o),
    wd: int(w),
    at: int(i),
    rank: &GraphCount(w) >> _
): bool = let
    val current = rank
in
    if current >= wd then
        false
    else let
        val () = arrayptr_set_at<GraphRank(w)>(ranks, g1int2uint_int_size(o + at), current)
        val () = arrayptr_set_at<GlyphLinkId>(nodes, g1int2uint_int_size(o + current), at)
    in
        rank := current + 1;
        true
    end
end

fun marked{nb:nat}{n,w,o,c,i:nat | o + w <= c; i < n}{la,lb:addr}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    md: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    h: OtLookupInfo(2),
    nodes: !arrayptr(GlyphLinkId, la, c),
    ranks: !arrayptr(GraphRank(w), lb, c),
    o: int(o),
    wd: int(w),
    at: int(i),
    rank: &GraphCount(w) >> _
): bool =
    if at >= wd then
        false
    else let
        var core: GlyphCore = glyph_storage_core(s, at)
        val keep = glyph_metadata_allows_core(b, md, h.flags, h.markSet, core)
    in
        if keep then
            ranking(nodes, ranks, o, wd, at, rank)
        else let
            val () = arrayptr_set_at<GraphRank(w)>(ranks, g1int2uint_int_size(o + at), ~1)
        in
            true
        end
    end

fun walk{nb:nat}{n,k,w,o,c:nat | o + w <= c}{la,lb:addr}{gm:nat | gm <= nb} .<k>. (
    left: int(k),
    b: !BufN(nb),
    md: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    h: OtLookupInfo(2),
    nodes: !arrayptr(GlyphLinkId, la, c),
    ranks: !arrayptr(GraphRank(w), lb, c),
    o: int(o),
    wd: int(w),
    node: GlyphLink(n),
    rank: &GraphCount(w) >> _
): GlyphPositionStatus =
    if node < 0 then
        PositionReady()
    else if left = 0 then
        PositionReference()
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => PositionReference()
        | @{found = true, at = at} => let
                val links = glyph_storage_links(s, at)
            in
                if marked(b, md, s, h, nodes, ranks, o, wd, at, rank) then
                    walk(left - 1, b, md, s, meta, h, nodes, ranks, o, wd, links.next, rank)
                else
                    PositionReference()
            end

fun walked{nb:nat}{n,w,o,c:nat | o + w <= c}{la,lb:addr}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    md: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    h: OtLookupInfo(2),
    nodes: !arrayptr(GlyphLinkId, la, c),
    ranks: !arrayptr(GraphRank(w), lb, c),
    o: int(o),
    wd: int(w),
    rank: &GraphCount(w) >> _
): GlyphPositionStatus = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        walk(live, b, md, s, meta, h, nodes, ranks, o, wd, ~1, rank)
    | @{at = true, done = _, node = first} =>
        walk(live, b, md, s, meta, h, nodes, ranks, o, wd, first, rank)
    | @{at = false, done = false, node = _} => PositionReference()
end

(* Row index of the lookup: its row [index*w, index*w+w) lies inside the cells because index < l. *)
fun tables
    {nb:nat}
    {gp:nat | gp <= nb}
    {n,k,i,l,w,c:nat | i <= k; k <= l}
    {la,lb,ld:addr}
    {gm:nat | gm <= nb}
    .<k-i>.
(
    pf: MUL(l, w, c) | index: int(i),
    b: !BufN(nb),
    t: !OtPositionGraphEntries(gp, k, k),
    md: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !arrayptr(GlyphLinkId, la, c),
    ranks: !arrayptr(GraphRank(w), lb, c),
    counts: !arrayptr(GraphCount(w), ld, l),
    wd: int(w)
): GlyphPositionStatus = let
    val+ OtPositionGraphEntries(pfe, gc | rows, k, filled) = t
in
    if index = k then
        PositionReady()
    else let
        var loan: OtPositionGraphEntry(gp) = PositionGraphVacant()
        val () = array_exch_at<OtPositionGraphEntry(gp)>(!rows, i2sz(index), loan)
        val info = header(loan)
        val h = info.header
        val () = array_exch_at<OtPositionGraphEntry(gp)>(!rows, i2sz(index), loan)
        val () = ot_position_graph_entry_dispose(loan)
        var rank: GraphCount(w) = 0
        val o = glyph_position_lookup_graph_row_start(pf | index, wd)
        val status =
            if info.vacant then
                PositionReference()
            else
                walked(b, md, s, meta, h, nodes, ranks, o, wd, rank)
        val () = arrayptr_set_at<GraphCount(w)>(counts, g1int2uint_int_size(index), rank)
    in
        if glyph_position_ready(status) then
            tables(pf | index + 1, b, t, md, s, meta, nodes, ranks, counts, wd)
        else
            status
    end
end

fun built{nb:nat}{gp:nat | gp <= nb}{n,k,l,w,c:nat}{la,lb,ld:addr}{gm:nat | gm <= nb}(
    pf: MUL(l, w, c) | k: int(k),
    b: !BufN(nb),
    t: !OtPositionGraphEntries(gp, k, k),
    md: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !arrayptr(GlyphLinkId, la, c),
    ranks: !arrayptr(GraphRank(w), lb, c),
    counts: !arrayptr(GraphCount(w), ld, l),
    l: int(l),
    wd: int(w)
): GlyphPositionStatus =
    if k <= l then
        tables(pf | 0, b, t, md, s, meta, nodes, ranks, counts, wd)
    else
        PositionReference()

implement glyph_position_lookup_graph_map_build(b, g, m, s, meta, map) = let
    val+ OtPositionGraphAt(font, glyphs, limits, t) = g
    val+ OtPositionGraphEntries(pfe, gc | rows, k, filled) = t
    val+ GraphMapOf(pf | nodes, ranks, counts, active, l, w) = map
in
    built(pf | k, b, t, m, s, meta, nodes, ranks, counts, l, w)
end
