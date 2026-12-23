#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

fn stepped
    {nb:nat}
    {n,c,d,j:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm,tm:nat | gm <= nb; tm <= nb}
(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    t: !OtLigationTables(tm, j, j),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta >> _,
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep =
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => glyph_substitution_fault(GlyphPassReference())
    | @{found = true, at = at} => let
            val r = glyph_ligature_step(
                b,
                t,
                m,
                s,
                meta,
                h.flags,
                h.markSet,
                o.selection,
                at,
                glyphs,
                nodes,
                weights,
                slots,
                remaining
            )
        in
            glyph_substitution_done(r.status, r.next, r.matched, @{node = ~1, first = 0, added = 0})
        end

fn apply{nb:nat}{n,c,d:nat}{q:pos | q <= 65535; 4 * q <= c; q <= d}{gm,tm:nat | gm <= nb; tm <= nb}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    t: !OtLigationTables(tm, n, n),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep = let
    val+ @GlyphRun(phase, meta, s) = run
    val r = stepped(b, h, t, m, s, meta, o, node, glyphs, nodes, weights, slots, remaining)
    prval () = fold@(run)
in
    r
end

implement glyph_substitution_ligature(
    b,
    e,
    m,
    run,
    o,
    node,
    glyphs,
    nodes,
    weights,
    slots,
    remaining
) =
    case+ e of
    | SubstitutionGraphLigature(h, t) => let
            val+ OtLigationLookupAt(info, count, maximum, tables) = t
        in
            apply(b, info, tables, m, run, o, node, glyphs, nodes, weights, slots, remaining)
        end
    | SubstitutionGraphVacant() => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphSingle(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphMultiple(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphAlternate(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphReverse(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphContext(h, t) => glyph_substitution_fault(GlyphPassReference())
