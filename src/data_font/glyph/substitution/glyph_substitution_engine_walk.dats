#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

fn invariant():<> GlyphSubstitutionCounts =
    @{status = GlyphPassReference(), visited = 0, matches = 0}

(* A chain-context lookup no subtable of which opens at the glyph leaves it unchanged: no frame. *)
fn visit{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    lookup: natLte(65535),
    o: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    node: GlyphLinkId,
    before: GlyphView,
    generation: &Sz >> Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent =
    if glyph_substitution_context_closed(b, entries, lookup, before) then
        glyph_substitution_event_done(0, before.links.next, false)
    else
        glyph_substitution_nested(b, entries, m, run, lookup, node, o, w, generation, remaining)

(* A node with left still to take: live - left nodes were visited before it. *)
fun walk{nb,im,en:nat | im <= nb}{n,live:nat | n <= live}{gm:nat | gm <= nb} .<n>. (
    left: int(n),
    live: int(live),
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    lookup: natLte(65535),
    o: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    d: GlyphSubstitutionTraversal,
    node: GlyphLinkId,
    generation: &Sz >> Sz,
    remaining: &WorkLeft >> WorkLeft,
    matches: Sz
):<1> GlyphSubstitutionCounts =
    if ieq(node, ~1) then
        @{status = GlyphPassApplied(), visited = live - left, matches = matches}
    else if left = 0 then
        invariant()
    else let
        val before = glyph_run_query(run, node)
        val event = visit(b, entries, m, run, lookup, o, w, node, before, generation, remaining)
    in
        case+ event.kind of
        | SubFault() => @{status = event.status, visited = live - left, matches = matches}
        | SubContinue() => invariant()
        | SubReturned() => let
                val next =
                    case+ d of
                    | SubForward() => event.next
                    | SubReverse() => before.links.previous
            in
                walk(
                    left - 1,
                    live,
                    b,
                    entries,
                    m,
                    run,
                    lookup,
                    o,
                    w,
                    d,
                    next,
                    generation,
                    remaining,
                    glyph_count_sum(matches, if event.matched then 1 else 0)
                )
            end
    end

implement glyph_substitution_walk(b, entries, m, run, lookup, o, w, remaining) = let
    val meta = glyph_run_meta(run)
    val d = glyph_substitution_traversal(entries, lookup)
    val first =
        case+ d of
        | SubForward() => meta.head
        | SubReverse() => meta.tail
    var generation: Sz = 0
    val live = meta.live
in
    walk(live, live, b, entries, m, run, lookup, o, w, d, first, generation, remaining, 0)
end
