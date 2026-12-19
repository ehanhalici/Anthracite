#include "data_font/glyph/position/glyph_position_schedule_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/position_lookup/ot_position_graph.sats"

fn allocated{nb:nat}{gp:nat | gp <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    d: GlyphPositionDirection,
    capacity: GlyphPositionLookupGraphCapacity
):<1> GlyphPositionStageResult = let
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
in
    case+ glyph_window_make(limits) of
    | ~WindowRejected(status) =>
        PositionStageResult(p, glyph_position_lookup_graph_window_status(status), 0, 0)
    | ~WindowAllocated(w) => let
            val result = glyph_position_schedule_execute(b, g, s, m, p, d, w, capacity)
            val () = glyph_window_dispose(w)
        in
            result
        end
end

fn checked{nb:nat}{gp:nat | gp <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    d: GlyphPositionDirection
):<1> GlyphPositionStageResult = let
    val+ PositionAccumulating(run, scale) = p
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, total, filled) = entries
    var meta: GlyphRunMeta = glyph_run_meta(run)
    val capacity = glyph_position_lookup_graph_capacity(total, meta, limits)
in
    if glyph_position_ready(capacity.status) then
        allocated(b, g, s, m, p, d, capacity)
    else
        PositionStageResult(p, capacity.status, 0, 0)
end

implement glyph_position_schedule_apply_bound(b, g, s, m, p, d) = let
    val+ PositionAccumulating(run, scale) = p
    var meta: GlyphRunMeta = glyph_run_meta(run)
    val status = glyph_position_schedule_check(g, s, m, meta)
    val info = ot_shape_schedule_info(s)
in
    if not(glyph_position_ready(status)) then
        PositionStageResult(p, status, 0, 0)
    else if ieq(info.count, 0) then
        PositionStageResult(p, PositionReady(), 0, 0)
    else
        checked(b, g, s, m, p, d)
end
