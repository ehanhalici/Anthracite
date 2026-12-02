#include "data_font/glyph/substitution/glyph_substitution_stage_internal.hats"

(* A stage plan holds at most 65535 lookups (the bound of OtStagePlan), so the id table is at most 4 * 65535 bytes. *)
fun ids_make{n:nat | n <= 65535}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

(* The lookup of the step with left still to take is count - left: the plan is read in order. *)
fun fill{l,c,k,m:nat | 4 * k <= c; l <= k} .<l>. (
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
            fill(left - 1, plan, ids, count, total)
        end
    end

fun selected{k,m:nat}(
    t: !OtLayoutTable(1, 0),
    plan: !OtStagePlan(1, k, m),
    g: OtSubstitutionGraph,
    options: GlyphSubstitutionOptions
): GlyphSubstitutionStageRead = let
    val+ OtStagePlan(entries, owners, count, spent) = plan
    val ids = ids_make(count)
    val info = ot_layout_info(t)
    val valid = fill(count, plan, ids, count, info.lookupCount)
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

implement glyph_substitution_stage_parse(b, t, plan, m, options) = let
    val info = glyph_metadata_info_of(m)
in
    case+ ot_substitution_graph_parse(b, t, info.font, info.glyphs) of
    | ~SubstitutionGraphRejected(e) => SubStageRejected(e)
    | ~SubstitutionGraphAccepted(g) => selected(t, plan, g, options)
end

implement glyph_substitution_stage_dispose(stage) = let
    val+ ~GlyphSubstitutionStage(g, ids, options, count) = stage
in
    ot_substitution_graph_dispose(g);
    bufn_free(ids)
end
