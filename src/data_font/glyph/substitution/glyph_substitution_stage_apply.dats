#include "data_font/glyph/substitution/glyph_substitution_stage_internal.hats"

typedef StageCounts = @{
    status = GlyphPassStatus,
    applied = Nat,
    matches = int
}

(* The id of the step with left still to take is count - left: the stage is read in order, and a
   finished walk has applied every lookup. *)
fun walk{nb,im,en:nat | im <= nb}{l,c,q:nat | 4 * q <= c; l <= q}{gm:nat | gm <= nb} .<l>. (
    left: int(l),
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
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
            entries,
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
                entries,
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

fun transaction{nb,im,en:nat | im <= nb}{c,n:nat | 4 * n <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    ids: !BufN(c),
    options: GlyphSubstitutionOptions,
    count: int(n),
    m: !GlyphMetadataOf(gm),
    source: GlyphRun(1),
    workspace: GlyphSubstitutionWorkspace,
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    var run: GlyphRun(1) = glyph_run_clone(source)
    and w: GlyphSubstitutionWorkspace = workspace
    val result = walk(count, b, entries, ids, count, options, m, run, w, 0, remaining)
    val () = glyph_substitution_workspace_dispose(w)
in
    finish(source, run, result)
end

fun allocated{nb,im,en:nat | im <= nb}{c,n:nat | 4 * n <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    ids: !BufN(c),
    options: GlyphSubstitutionOptions,
    count: int(n),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val capacity = glyph_substitution_capacity(run, limits)
in
    case+ glyph_substitution_workspace_make(limits, capacity) of
    | ~SubWorkspaceRejected(e) => SubStageResult(run, e, 0, 0)
    | ~SubWorkspaceAccepted(w) => transaction(b, entries, ids, options, count, m, run, w, remaining)
end

(* The graph is bound to the first image bytes of its image: applied with fewer, the whole stage is one
   logged miss. This is the one comparison of the application. *)
fun bound{nb,im,en:nat}{c,n:nat | 4 * n <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    image: int(im),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    ids: !BufN(c),
    options: GlyphSubstitutionOptions,
    count: int(n),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult =
    if ot_substitution_graph_image_fits(b, image) then
        allocated(b, limits, entries, ids, options, count, m, run, remaining)
    else let
        val () = glyph_substitution_graph_refused()
    in
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    end

implement glyph_substitution_stage_budget(b, stage, m, run, remaining) = let
    val+ GlyphSubstitutionStage(g, ids, options, count) = stage
    val+ OtSubstitutionGraph(image, graph) = g
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = graph
    val status = glyph_substitution_validate_graph(font, glyphs, entries, m, run)
in
    if not(glyph_substitution_ready(status)) then
        SubStageResult(run, status, 0, 0)
    else if ieq(count, 0) then
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    else
        bound(b, image, limits, entries, ids, options, count, m, run, remaining)
end

implement glyph_substitution_stage_apply(b, stage, m, run) = let
    var remaining: int = GLYPH_WORK_BUDGET
in
    glyph_substitution_stage_budget(b, stage, m, run, remaining)
end
