#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"
staload "data_font/glyph/pass/glyph_pass_reverse_work.sats"

fun queried{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphSubstitutionOptions,
    at: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphSubstitutionStep = let
    val links = glyph_storage_links(s, at)
    val r = glyph_reverse_query(b, t, m, s, meta, o.selection, at, w, remaining)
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

fun apply{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    o: GlyphSubstitutionOptions,
    node: int,
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphSubstitutionStep = let
    val+ GlyphRun(phase, meta0, s) = run
    var meta: GlyphRunMeta = meta0
in
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => glyph_substitution_fault(GlyphPassReference())
    | @{found = true, at = at} => queried(b, t, m, s, meta, o, at, w, remaining)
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
