#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_work.sats"

fn present(kind: GlyphViewKind):<> bool =
    case+ kind of
    | GlyphPresent() => true
    | GlyphMissing() => false

fn dispatch
    {nb,im:nat | im <= nb}
    {c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    e: !OtSubstitutionGraphEntryOf(im),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    output: &Buf >> Buf,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    maximum: Nat,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep =
    case+ e of
    | SubstitutionGraphVacant() => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphSingle(h, t) => glyph_substitution_scalar(b, e, run, o, node)
    | SubstitutionGraphAlternate(h, t) => glyph_substitution_scalar(b, e, run, o, node)
    | SubstitutionGraphMultiple(h, t) =>
        glyph_substitution_multiple(b, e, run, node, output, maximum, remaining)
    | SubstitutionGraphLigature(h, t) =>
        glyph_substitution_ligature(b, e, m, run, o, node, glyphs, nodes, weights, slots, remaining)
    | SubstitutionGraphReverse(h, t) =>
        glyph_substitution_reverse(b, e, m, run, o, node, w, remaining)
    | SubstitutionGraphContext(h, t) =>
        glyph_substitution_context(b, e, m, run, o, node, w, arena, remaining)

fn selected
    {nb,im:nat | im <= nb}
    {c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    e: !OtSubstitutionGraphEntryOf(im),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    output: &Buf >> Buf,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    maximum: Nat,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep = let
    val info = glyph_substitution_entry_info(e)
    and current = glyph_run_query(run, node)
    val h = info.header
in
    if info.vacant then
        glyph_substitution_fault(GlyphPassReference())
    else if not(glyph_pass_selected(o.selection, current.core.mask))
        orelse not(glyph_metadata_allows_glyph(
            b,
            m,
            h.flags,
            h.markSet,
            current.core.glyph,
            current.core.unicodeKind
        ))
    then
        glyph_substitution_unchanged(current.links.next)
    else let
        val steps = remaining
        val count = h.count
    in
        if count > steps then
            glyph_substitution_fault(GlyphPassCapacity())
        else let
            val () = remaining := steps - count
        in
            dispatch(
                b,
                e,
                m,
                run,
                o,
                node,
                w,
                arena,
                output,
                glyphs,
                nodes,
                weights,
                slots,
                maximum,
                remaining
            )
        end
    end
end

implement glyph_substitution_index_below(count, index) = if index < count then index else ~1

implement glyph_substitution_step{nb,im,n}{c,d}{q}{gm}(
    b,
    entries,
    m,
    run,
    o,
    lookup,
    node,
    w,
    arena,
    output,
    glyphs,
    nodes,
    weights,
    slots,
    maximum,
    remaining
) = let
    val+ OtSubstitutionGraphEntries(pf, gc | rows, count, filled) = entries
    val current = glyph_run_query(run, node)
    val l = glyph_substitution_index_below(count, lookup)
in
    if l < 0 then
        glyph_substitution_fault(GlyphPassReference())
    else if not(present(current.kind)) then
        glyph_substitution_fault(GlyphPassReference())
    else let
        var loan: OtSubstitutionGraphEntryOf(im) = SubstitutionGraphVacant()
        val () = array_exch_at<OtSubstitutionGraphEntryOf(im)>(!rows, i2sz(l), loan)
        val result = selected(
            b,
            loan,
            m,
            run,
            o,
            node,
            w,
            arena,
            output,
            glyphs,
            nodes,
            weights,
            slots,
            maximum,
            remaining
        )
        val () = array_exch_at<OtSubstitutionGraphEntryOf(im)>(!rows, i2sz(l), loan)
        val () = ot_substitution_graph_entry_dispose(loan)
    in
        result
    end
end
