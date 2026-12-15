#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

fun finish(
    source: GlyphRun(1),
    run: GlyphRun(1),
    result: GlyphSubstitutionCounts
): GlyphPassResult(1) =
    if glyph_substitution_ready(result.status) then let
        val () = glyph_run_dispose(source)
    in
        GlyphPassResult(run, result.status, result.visited, result.matches)
    end else let
        val () = glyph_run_dispose(run)
    in
        GlyphPassResult(source, result.status, 0, 0)
    end

fun transaction{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    source: GlyphRun(1),
    lookup: int,
    o: GlyphSubstitutionOptions,
    workspace: GlyphSubstitutionWorkspace,
    remaining: &int >> int
): GlyphPassResult(1) = let
    var run: GlyphRun(1) = glyph_run_clone(source)
    var w: GlyphSubstitutionWorkspace = workspace
    val result = glyph_substitution_walk(b, entries, m, run, lookup, o, w, remaining)
    val () = glyph_substitution_workspace_dispose(w)
in
    finish(source, run, result)
end

fun apply{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    lookup: int,
    o: GlyphSubstitutionOptions,
    remaining: &int >> int
): GlyphPassResult(1) = let
    val capacity = glyph_substitution_capacity(run, limits)
in
    case+ glyph_substitution_workspace_make(limits, capacity) of
    | ~SubWorkspaceRejected(e) => GlyphPassResult(run, e, 0, 0)
    | ~SubWorkspaceAccepted(w) => transaction(b, entries, m, run, lookup, o, w, remaining)
end

(* The graph is bound to the first image bytes of its image: applied with fewer, the whole application is
   one logged miss. This is the one comparison of the application. *)
fun bound{nb,im,en:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    image: int(im),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    lookup: int,
    o: GlyphSubstitutionOptions,
    remaining: &int >> int
): GlyphPassResult(1) =
    if ot_substitution_graph_image_fits(b, image) then
        apply(b, limits, entries, m, run, lookup, o, remaining)
    else let
        val () = glyph_substitution_graph_refused()
    in
        GlyphPassResult(run, GlyphPassApplied(), 0, 0)
    end

implement glyph_substitution_lookup_budget(b, g, m, run, lookup, o, remaining) = let
    val+ OtSubstitutionGraph(image, graph) = g
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = graph
    val status = glyph_substitution_validate(font, glyphs, entries, m, run, lookup)
in
    if glyph_substitution_ready(status) then
        bound(b, image, limits, entries, m, run, lookup, o, remaining)
    else
        GlyphPassResult(run, status, 0, 0)
end

implement glyph_substitution_lookup(b, g, m, run, lookup, o) = let
    var remaining: int = GLYPH_WORK_BUDGET
in
    glyph_substitution_lookup_budget(b, g, m, run, lookup, o, remaining)
end
