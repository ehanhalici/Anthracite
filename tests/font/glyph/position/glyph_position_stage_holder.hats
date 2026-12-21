#include "font/opentype/layout/ot_layout_holder.hats"

(* Test holder of a stage: the layout table of the test is bound to its image; the rows of the plan
   become a schedule over the graph of the table. *)
fun stage_rows{n,i,k,m:nat | i + n <= k} .<n>. (
    left: int(n),
    p: !OtStagePlan(2, k, m),
    s: !OtShapeSchedule(2, k),
    index: int(i)
): void =
    if left = 0 then
        ()
    else let
        val _ = ot_shape_schedule_set(
            s,
            index,
            @{
                lookup = ot_plan_lookup(p, index),
                stage = ShapePositioning(),
                selection = @{kind = GlyphAll(), mask = 0u}
            }
        )
    in
        stage_rows(left - 1, p, s, index + 1)
    end

fun position_stage_parse{n,m:nat}{nb:nat}{gm:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(2, 0),
    plan: !OtStagePlan(2, n, m),
    metadata: !GlyphMetadataOf(gm)
): Option_vt(PositionTestStage) = let
    val info = glyph_metadata_info_of(metadata)
in
    if info.glyphs < 1 then
        None_vt()
    else
        case+ ot_position_graph_parse(b, table, info.font, info.glyphs) of
        | ~PositionGraphRejected(e) => None_vt()
        | ~PositionGraphAccepted(g) => let
                val count = ot_plan_lookup_count(plan)
                val s = ot_shape_schedule_make{2}(count, info.font, info.glyphs)
                val () = stage_rows(count, plan, s, 0)
            in
                Some_vt(PositionTestStage(g, s))
            end
end
