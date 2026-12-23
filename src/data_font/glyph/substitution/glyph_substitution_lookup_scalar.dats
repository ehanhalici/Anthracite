#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"

fn changed{n:nat}(
    s: !GlyphStorage(n),
    at: GlyphNode(n),
    result: GsubSingleResult
):<!wrt> GlyphSubstitutionStep = let
    val links = glyph_storage_links(s, at)
in
    if not(result.matched) then
        glyph_substitution_unchanged(links.next)
    else let
        var core: GlyphCore = glyph_storage_core(s, at)
        val () = glyph_storage_set_core(s, at, glyph_run_new_glyph(core, result.glyph))
    in
        glyph_substitution_done(
            GlyphPassApplied(),
            links.next,
            true,
            @{node = ~1, first = 0, added = 0}
        )
    end
end

fn replace(
    run: !GlyphRun(1),
    node: GlyphLinkId,
    result: GsubSingleResult
):<!wrt> GlyphSubstitutionStep = let
    val+ GlyphRun(phase, meta, s) = run
in
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => glyph_substitution_fault(GlyphPassReference())
    | @{found = true, at = at} => changed(s, at, result)
end

fn chosen(
    run: !GlyphRun(1),
    node: GlyphLinkId,
    result: GsubAlternateResult
):<!wrt> GlyphSubstitutionStep = let
    val glyph = result.glyph
in
    case+ result.found of
    | SequenceMatched() => replace(run, node, @{matched = true, glyph = glyph})
    | SequenceMissed() => replace(run, node, @{matched = false, glyph = glyph})
    | SequenceOutside() => glyph_substitution_fault(GlyphPassSequence())
end

implement glyph_substitution_scalar(b, e, run, options, node) = let
    val view = glyph_run_query(run, node)
in
    case+ e of
    | SubstitutionGraphSingle(h, t) =>
        replace(run, node, ot_single_lookup_query_bound(b, t, view.core.glyph))
    | SubstitutionGraphAlternate(h, t) =>
        chosen(run, node, ot_alternate_lookup_query_bound(b, t, view.core.glyph, options.alternate))
    | SubstitutionGraphVacant() => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphMultiple(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphLigature(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphReverse(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphContext(h, t) => glyph_substitution_fault(GlyphPassReference())
end
