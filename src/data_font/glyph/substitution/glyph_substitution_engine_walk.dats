#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

fun invariant(): GlyphSubstitutionCounts =
    @{status = GlyphPassReference(), visited = 0, matches = 0}

(* A chain-context lookup no subtable of which opens at the glyph leaves it unchanged: no frame. *)
fun visit{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    lookup: int,
    o: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    node: int,
    before: GlyphView,
    generation: &int >> int,
    remaining: &int >> int
): GlyphSubstitutionEvent =
    if glyph_substitution_context_closed(b, g, lookup, before) then
        glyph_substitution_event_done(0, before.links.next, false)
    else
        glyph_substitution_nested(b, g, m, run, lookup, node, o, w, generation, remaining)

fun walk{nb:nat}{n:nat}{gm:nat | gm <= nb} .<n>. (
    left: int(n),
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    lookup: int,
    o: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    d: GlyphSubstitutionTraversal,
    node: int,
    generation: &int >> int,
    remaining: &int >> int,
    visited: int,
    matches: int
): GlyphSubstitutionCounts =
    if ieq(node, ~1) then
        @{status = GlyphPassApplied(), visited = visited, matches = matches}
    else if left = 0 then
        invariant()
    else let
        val before = glyph_run_query(run, node)
        val event = visit(b, g, m, run, lookup, o, w, node, before, generation, remaining)
    in
        case+ event.kind of
        | SubFault() => @{status = event.status, visited = visited, matches = matches}
        | SubContinue() => invariant()
        | SubReturned() => let
                val next =
                    case+ d of
                    | SubForward() => event.next
                    | SubReverse() => before.links.previous
            in
                walk(
                    left - 1,
                    b,
                    g,
                    m,
                    run,
                    lookup,
                    o,
                    w,
                    d,
                    next,
                    generation,
                    remaining,
                    iadd(visited, 1),
                    iadd(matches, if event.matched then 1 else 0)
                )
            end
    end

implement glyph_substitution_walk(b, g, m, run, lookup, o, w, remaining) = let
    val meta = glyph_run_meta(run)
    val d = glyph_substitution_traversal(g, lookup)
    val first =
        case+ d of
        | SubForward() => meta.head
        | SubReverse() => meta.tail
    var generation: int = 0
    val live = meta.live
in
    walk(live, b, g, m, run, lookup, o, w, d, first, generation, remaining, 0, 0)
end
