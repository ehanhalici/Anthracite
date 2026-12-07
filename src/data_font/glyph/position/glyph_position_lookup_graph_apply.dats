#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/position_lookup/ot_position_graph.sats"

fun execute{nb:nat}{gp:nat | gp <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    lookup: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    w: !GlyphContextWindow,
    capacity: GlyphPositionLookupGraphCapacity
): GlyphPositionResult = let
    val+ @PositionAccumulating(run, scale) = p
    val+ @GlyphRun(phase, meta, s) = run
    var matches: int = 0
    var read: GlyphRunMeta = meta
    val status = glyph_position_lookup_graph_scratch(
        b,
        g,
        m,
        s,
        read,
        scale,
        selection,
        d,
        lookup,
        w,
        capacity,
        matches
    )
    val live =
        if glyph_position_ready(status) then
            meta.live
        else
            0
    val done =
        if glyph_position_ready(status) then
            matches
        else
            0
    prval () = fold@(run)
    prval () = fold@(p)
in
    GlyphPositionResult(p, status, live, done)
end

fun allocated{nb:nat}{gp:nat | gp <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    lookup: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    capacity: GlyphPositionLookupGraphCapacity
): GlyphPositionResult = let
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
in
    case+ glyph_window_make(limits) of
    | ~WindowRejected(status) =>
        GlyphPositionResult(p, glyph_position_lookup_graph_window_status(status), 0, 0)
    | ~WindowAllocated(w) => let
            val result = execute(b, g, m, p, lookup, selection, d, w, capacity)
            val () = glyph_window_dispose(w)
        in
            result
        end
end

fun checked{nb:nat}{gp:nat | gp <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    lookup: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection
): GlyphPositionResult = let
    val+ PositionAccumulating(run, scale) = p
    var meta: GlyphRunMeta = glyph_run_meta(run)
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, count, filled) = entries
    val capacity = glyph_position_lookup_graph_capacity(count, meta, limits)
in
    if glyph_position_ready(capacity.status) then
        allocated(b, g, m, p, lookup, selection, d, capacity)
    else
        GlyphPositionResult(p, capacity.status, 0, 0)
end

fun bound{nb:nat}{gp:nat | gp <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    lookup: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection
): GlyphPositionResult = let
    val+ PositionAccumulating(run, scale) = p
    var meta: GlyphRunMeta = glyph_run_meta(run)
    val status = glyph_position_lookup_graph_check(g, m, meta, lookup)
in
    if glyph_position_ready(status) then
        checked(b, g, m, p, lookup, selection, d)
    else
        GlyphPositionResult(p, status, 0, 0)
end

(* The graph was bound to the first gp bytes of its image: the one comparison of the graph application,
   after which every lookup of it is read with no comparison. *)
implement glyph_position_lookup_graph_lookup(b, g, m, p, lookup, selection, d) = let
    val+ OtPositionGraph(gp, inner) = g
in
    if ot_position_graph_fits(b, gp) then
        bound(b, inner, m, p, lookup, selection, d)
    else let
        val () = ot_position_graph_refused()
    in
        GlyphPositionResult(p, PositionReference(), 0, 0)
    end
end
