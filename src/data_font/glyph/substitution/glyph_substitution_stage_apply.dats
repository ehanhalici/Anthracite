#include "data_font/glyph/substitution/glyph_substitution_stage_internal.hats"

typedef StageCounts = @{
    status = GlyphPassStatus,
    applied = Nat,
    matches = int
}

(* The id of the step with left still to take is count - left: the stage is read in order, and a
   finished walk has applied every lookup. *)
fun walk{nb:nat}{l,c,q:nat | 4 * q <= c; l <= q}{gm:nat | gm <= nb} .<l>. (
    left: int(l),
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    ids: !BufN(c),
    count: int(q),
    options: GlyphSubstitutionOptions,
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    matches: int,
    remaining: &int >> int
): StageCounts =
    if left = 0 then
        @{status = GlyphPassApplied(), applied = count, matches = matches}
    else let
        val result = glyph_substitution_walk(
            b,
            g,
            m,
            run,
            bufn_get32(ids, count - left),
            options,
            w,
            remaining
        )
    in
        case+ result.status of
        | GlyphPassApplied() => walk(
                left - 1,
                b,
                g,
                ids,
                count,
                options,
                m,
                run,
                w,
                iadd(matches, result.matches),
                remaining
            )
        | GlyphPassDomain() => @{status = result.status, applied = 0, matches = 0}
        | GlyphPassReference() => @{status = result.status, applied = 0, matches = 0}
        | GlyphPassCapacity() => @{status = result.status, applied = 0, matches = 0}
    end

fun finish(
    source: GlyphRun(1),
    run: GlyphRun(1),
    result: StageCounts
): GlyphSubstitutionStageResult =
    if glyph_substitution_ready(result.status) then let
        val () = glyph_run_dispose(source)
    in
        SubStageResult(run, result.status, result.applied, result.matches)
    end else let
        val () = glyph_run_dispose(run)
    in
        SubStageResult(source, result.status, 0, 0)
    end

fun transaction{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    stage: !GlyphSubstitutionStage,
    m: !GlyphMetadataOf(gm),
    source: GlyphRun(1),
    workspace: GlyphSubstitutionWorkspace,
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val+ GlyphSubstitutionStage(g, ids, options, count) = stage
    var run: GlyphRun(1) = glyph_run_clone(source)
    and w: GlyphSubstitutionWorkspace = workspace
    val result = walk(count, b, g, ids, count, options, m, run, w, 0, remaining)
    val () = glyph_substitution_workspace_dispose(w)
in
    finish(source, run, result)
end

fun allocated{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    stage: !GlyphSubstitutionStage,
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val+ GlyphSubstitutionStage(g, ids, options, count) = stage
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
    val capacity = glyph_substitution_capacity(run, limits)
in
    case+ glyph_substitution_workspace_make(limits, capacity) of
    | ~SubWorkspaceRejected(e) => SubStageResult(run, e, 0, 0)
    | ~SubWorkspaceAccepted(w) => transaction(b, stage, m, run, w, remaining)
end

implement glyph_substitution_stage_budget(b, stage, m, run, remaining) = let
    val+ GlyphSubstitutionStage(g, ids, options, count) = stage
    val status = glyph_substitution_validate_graph(g, m, run)
in
    if not(glyph_substitution_ready(status)) then
        SubStageResult(run, status, 0, 0)
    else if ieq(count, 0) then
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    else
        allocated(b, stage, m, run, remaining)
end

implement glyph_substitution_stage_apply(b, stage, m, run) = let
    var remaining: int = GLYPH_WORK_BUDGET
in
    glyph_substitution_stage_budget(b, stage, m, run, remaining)
end
