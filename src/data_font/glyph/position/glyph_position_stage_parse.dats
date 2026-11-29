#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/position_lookup/ot_position_graph.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"
staload "data_font/glyph/position/glyph_position_stage_work.sats"
staload "data_font/glyph/position/glyph_position_stage.sats"

fun ids_make{n:nat}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

fun fill{n,i,c,k,m:nat | 4 * k <= c; i + n <= k} .<n>. (
    left: int(n),
    p: !OtStagePlan(2, k, m),
    ids: !BufN(c),
    index: int(i),
    count: int(k),
    total: int
): bool =
    if left = 0 then
        true
    else let
        val id = ot_plan_lookup(p, index)
    in
        if ilt(id, 0) orelse ige(id, total) then
            false
        else let
            val () = bufn_set32(ids, index, id)
        in
            fill(left - 1, p, ids, index + 1, count, total)
        end
    end

fun selected{k,m:nat}(
    t: !OtLayoutTable(2, 0),
    p: !OtStagePlan(2, k, m),
    g: OtPositionGraph,
    selection: GlyphSelection
): GlyphPositionStageRead = let
    val count = ot_plan_lookup_count(p)
    val ids = ids_make(count)
    val info = ot_layout_info(t)
    val valid = fill(count, p, ids, 0, count, info.lookupCount)
in
    if valid then
        PositionStageAccepted(GlyphPositionStage(g, ids, selection, count))
    else let
        val () = bufn_free(ids)
        and () = ot_position_graph_dispose(g)
    in
        PositionStageRejected(ot_error(OtReference(), info.span))
    end
end

implement glyph_position_stage_parse(b, t, p, m, selection) = let
    val info = glyph_metadata_info_of(m)
in
    case+ ot_position_graph_parse(b, t, info.font, info.glyphs) of
    | ~PositionGraphRejected(e) => PositionStageRejected(e)
    | ~PositionGraphAccepted(g) => selected(t, p, g, selection)
end
