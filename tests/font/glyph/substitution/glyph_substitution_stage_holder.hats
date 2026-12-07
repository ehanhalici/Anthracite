staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage.sats"
#include "font/opentype/layout/ot_layout_holder.hats"

(* Test holder of the stage parse: the layout table of the test is bound to its image; the stage of the
   library is parsed from the graph of the table. *)
(* A stage plan holds at most 65535 lookups (the bound of OtStagePlan), so the id table is at most 4 * 65535 bytes. *)
fun stage_ids_make{n:nat | n <= 65535}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

(* The lookup of the step with left still to take is count - left: the plan is read in order. *)
fun stage_ids_fill{l,c,k,m:nat | 4 * k <= c; l <= k} .<l>. (
    left: int(l),
    plan: !OtStagePlan(1, k, m),
    ids: !BufN(c),
    count: int(k),
    total: int
): bool =
    if left = 0 then
        true
    else let
        val index = count - left
        val id = ot_plan_lookup(plan, index)
    in
        if ilt(id, 0) orelse ige(id, total) then
            false
        else let
            val () = bufn_set32(ids, index, id)
        in
            stage_ids_fill(left - 1, plan, ids, count, total)
        end
    end

fun stage_selected{k,m:nat}(
    t: !OtLayoutTable(1, 0),
    plan: !OtStagePlan(1, k, m),
    g: OtSubstitutionGraph,
    options: GlyphSubstitutionOptions
): GlyphSubstitutionStageRead = let
    val+ OtStagePlan(entries, owners, count, spent) = plan
    val ids = stage_ids_make(count)
    val info = ot_layout_info(t)
    val valid = stage_ids_fill(count, plan, ids, count, info.lookupCount)
in
    if valid then
        SubStageAccepted(GlyphSubstitutionStage(g, ids, options, count))
    else let
        val () = bufn_free(ids)
        and () = ot_substitution_graph_dispose(g)
    in
        SubStageRejected(ot_error(OtReference(), info.span))
    end
end

fun glyph_substitution_stage_parse{n,m:nat}{nb:nat}{gm:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(1, 0),
    plan: !OtStagePlan(1, n, m),
    metadata: !GlyphMetadataOf(gm),
    options: GlyphSubstitutionOptions
): GlyphSubstitutionStageRead = let
    val info = glyph_metadata_info_of(metadata)
in
    case+ ot_substitution_graph_parse(b, table, info.font, info.glyphs) of
    | ~SubstitutionGraphRejected(e) => SubStageRejected(e)
    | ~SubstitutionGraphAccepted(g) => stage_selected(table, plan, g, options)
end
