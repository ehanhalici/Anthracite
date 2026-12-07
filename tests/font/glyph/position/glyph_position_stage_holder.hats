staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"
staload "data_font/glyph/position/glyph_position_stage.sats"
#include "font/opentype/layout/ot_layout_holder.hats"

(* Test holder of the stage parse: the layout table of the test is bound to its image; the stage of the
   library is parsed from the graph of the table. *)
fun stage_ids_make{n:nat}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

fun stage_ids_fill{n,i,c,k,m:nat | 4 * k <= c; i + n <= k} .<n>. (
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
            stage_ids_fill(left - 1, p, ids, index + 1, count, total)
        end
    end

fun stage_selected{k,m:nat}(
    t: !OtLayoutTable(2, 0),
    p: !OtStagePlan(2, k, m),
    g: OtPositionGraph,
    selection: GlyphSelection
): GlyphPositionStageRead = let
    val count = ot_plan_lookup_count(p)
    val ids = stage_ids_make(count)
    val info = ot_layout_info(t)
    val valid = stage_ids_fill(count, p, ids, 0, count, info.lookupCount)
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

fun glyph_position_stage_parse{n,m:nat}{nb:nat}{gm:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(2, 0),
    plan: !OtStagePlan(2, n, m),
    metadata: !GlyphMetadataOf(gm),
    selection: GlyphSelection
): GlyphPositionStageRead = let
    val info = glyph_metadata_info_of(metadata)
in
    case+ ot_position_graph_parse(b, table, info.font, info.glyphs) of
    | ~PositionGraphRejected(e) => PositionStageRejected(e)
    | ~PositionGraphAccepted(g) => stage_selected(table, plan, g, selection)
end
