#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"
staload "data_font/glyph/pass/glyph_pass_reverse_work.sats"

fn queried{nb,lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphSubstitutionOptions,
    at: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep = let
    val links = glyph_storage_links(s, at)
    val r = glyph_reverse_query_bound{nb,lm}(b, t, m, s, meta, o.selection, at, w, remaining)
    val () =
        if r.matched then let
            var core: GlyphCore = glyph_storage_core(s, at)
        in
            glyph_storage_set_core(s, at, glyph_run_new_glyph(core, r.glyph))
        end else
            ()
in
    glyph_substitution_done(r.status, links.next, r.matched, @{node = ~1, first = 0, added = 0})
end

fn apply{nb,lm:nat | lm <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep = let
    val+ GlyphRun(phase, meta0, s) = run
    var meta: GlyphRunMeta = meta0
in
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => glyph_substitution_fault(GlyphPassReference())
    | @{found = true, at = at} => queried{nb,lm}(b, t, m, s, meta, o, at, w, remaining)
end

implement glyph_substitution_reverse(b, e, m, run, o, node, w, remaining) =
    case+ e of
    | SubstitutionGraphReverse(h, t) => apply(b, t, m, run, o, node, w, remaining)
    | SubstitutionGraphVacant() => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphSingle(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphMultiple(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphAlternate(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphLigature(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphContext(h, t) => glyph_substitution_fault(GlyphPassReference())
