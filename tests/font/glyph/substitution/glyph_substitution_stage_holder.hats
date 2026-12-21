#include "font/opentype/layout/ot_layout_holder.hats"
staload "data_font/opentype/shape/ot_shape_work.sats"

(* Test holder of a stage: the layout table of the test is bound to its image; the rows of the plan
   become a schedule over the graph of the table. *)
fun stage_rows{n,i,k,m:nat | i + n <= k} .<n>. (
    left: int(n),
    p: !OtStagePlan(1, k, m),
    s: !OtShapeSchedule(1, k),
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
                stage = ShapeStandard(),
                selection = @{kind = GlyphAll(), mask = 0u}
            }
        )
    in
        stage_rows(left - 1, p, s, index + 1)
    end

fun substitution_stage_parse{n,m:nat}{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(1, 0),
    plan: !OtStagePlan(1, n, m),
    metadata: !GlyphMetadata
): Option_vt(SubstitutionTestStage) = let
    val info = glyph_metadata_info(metadata)
in
    if info.glyphs < 1 then
        None_vt()
    else
        case+ ot_substitution_graph_parse(b, table, info.font, info.glyphs) of
        | ~SubstitutionGraphRejected(e) => None_vt()
        | ~SubstitutionGraphAccepted(g) => let
                val count = ot_plan_lookup_count(plan)
                val s = ot_shape_schedule_make{1}(count, info.font, info.glyphs)
                val () = stage_rows(count, plan, s, 0)
            in
                Some_vt(SubstitutionTestStage(g, s))
            end
end
