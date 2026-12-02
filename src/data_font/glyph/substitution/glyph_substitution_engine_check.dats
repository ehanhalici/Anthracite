#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

implement glyph_substitution_ready(status) =
    case+ status of
    | GlyphPassApplied() => true
    | GlyphPassDomain() => false
    | GlyphPassReference() => false
    | GlyphPassCapacity() => false

(* The entry of the step with left still to take is n - left: the rows are read in order. *)
fun headers{n,l:nat | l <= n}{gm:nat} .<l>. (
    left: int(l),
    entries: !OtSubstitutionGraphEntries(n, n),
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
): GlyphPassStatus = let
    val+ OtSubstitutionGraphEntries(pf, gc | rows, n, filled) = entries
in
    if left = 0 then
        GlyphPassApplied()
    else let
        val index = n - left
        var entry: OtSubstitutionGraphEntry = SubstitutionGraphVacant()
        val () = array_exch_at<OtSubstitutionGraphEntry>(!rows, i2sz(index), entry)
        val info = glyph_substitution_entry_info(entry)
        val h = info.header
        val status =
            if info.vacant then
                GlyphPassReference()
            else
                glyph_pass_domain_check(meta, m, meta.glyphs, h.flags, h.markSet, h.count)
        val () = array_exch_at<OtSubstitutionGraphEntry>(!rows, i2sz(index), entry)
        val () = ot_substitution_graph_entry_dispose(entry)
    in
        if glyph_substitution_ready(status) then
            headers(left - 1, entries, m, meta)
        else
            status
    end
end

implement glyph_substitution_validate_graph(g, m, run) = let
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
    val+ OtSubstitutionGraphEntries(pf, gc | rows, n, filled) = entries
    var meta: GlyphRunMeta = glyph_run_meta(run)
    val info = glyph_metadata_info_of(m)
in
    if ine(meta.font, font)
        orelse ine(info.font, font)
        orelse ine(meta.glyphs, glyphs)
        orelse ine(info.glyphs, glyphs)
    then
        GlyphPassDomain()
    else
        headers(n, entries, m, meta)
end

implement glyph_substitution_validate(g, m, run, lookup) = let
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
    val+ OtSubstitutionGraphEntries(pf, gc | rows, n, filled) = entries
in
    if ilt(lookup, 0) orelse ige(lookup, n) then
        GlyphPassReference()
    else
        glyph_substitution_validate_graph(g, m, run)
end

fun direction(entry: !OtSubstitutionGraphEntry): GlyphSubstitutionTraversal =
    case+ entry of
    | SubstitutionGraphReverse(h, t) => SubReverse()
    | SubstitutionGraphVacant() => SubForward()
    | SubstitutionGraphSingle(h, t) => SubForward()
    | SubstitutionGraphMultiple(h, t) => SubForward()
    | SubstitutionGraphAlternate(h, t) => SubForward()
    | SubstitutionGraphLigature(h, t) => SubForward()
    | SubstitutionGraphContext(h, t) => SubForward()

(* A lookup outside the graph has no direction of its own: it walks forward, and glyph_substitution_step then rejects it
   as GlyphPassReference. *)
fun traversal_at{n,i:nat | i < n}(
    rows: &(@[OtSubstitutionGraphEntry][n]),
    index: int(i)
): GlyphSubstitutionTraversal = let
    var entry: OtSubstitutionGraphEntry = SubstitutionGraphVacant()
    val () = array_exch_at<OtSubstitutionGraphEntry>(rows, i2sz(index), entry)
    val d = direction(entry)
    val () = array_exch_at<OtSubstitutionGraphEntry>(rows, i2sz(index), entry)
    val () = ot_substitution_graph_entry_dispose(entry)
in
    d
end

implement glyph_substitution_traversal(g, lookup) = let
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
    val+ OtSubstitutionGraphEntries(pf, gc | rows, n, filled) = entries
    val l = airlock_int(lookup)
in
    if l < 0 then
        SubForward()
    else if l >= n then
        SubForward()
    else
        traversal_at(!rows, l)
end
