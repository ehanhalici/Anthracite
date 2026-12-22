staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_work.sats"
staload "font/glyph/substitution/glyph_substitution_apply_contracts.sats"
staload "font/opentype/lookup_holder/ot_reverse_lookup_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"

fun ot_reverse_lookup_parse{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): OtReverseLookupRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_reverse_lookup_parse_bound(b, span, g) of
        | ~ReverseLookupBoundRejected(e) => ReverseLookupRejected(e)
        | ~ReverseLookupBoundAccepted(t) =>
            ReverseLookupAccepted(OtReverseLookup(bufn_capacity(b), t))
    ) else
        ReverseLookupRejected(ot_error(OtGlyphDomain(), span))
end

fun ot_reverse_lookup_dispose(t: OtReverseLookup): void = let
    val+ ~OtReverseLookup(m, inner) = t
in
    ot_reverse_lookup_dispose_of(inner)
end

fun reverse_lost{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtReverseLookupOf(m) = let
    val () = ot_substitution_graph_entry_dispose(entry)
in
    anth_die_box()
end

(* The lookup lent to the pass, taken back from its entry. *)
fun reverse_returned{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtReverseLookupOf(m) =
    case+ entry of
    | ~SubstitutionGraphReverse(h, t) => t
    | ~SubstitutionGraphVacant() => anth_die_box()
    | entry as SubstitutionGraphSingle(_, _) => reverse_lost(entry)
    | entry as SubstitutionGraphMultiple(_, _) => reverse_lost(entry)
    | entry as SubstitutionGraphAlternate(_, _) => reverse_lost(entry)
    | entry as SubstitutionGraphLigature(_, _) => reverse_lost(entry)
    | entry as SubstitutionGraphContext(_, _) => reverse_lost(entry)

fun glyph_pass_reverse_budget{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtReverseLookup,
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection,
    remaining: &WorkLeft >> WorkLeft
): GlyphPassResult(1) = let
    val+ @OtReverseLookup(image, inner) = lookup
in
    if image <= bufn_capacity(b) then let
        val+ OtReverseLookupAt(head, glyphs, limits, rows) = inner
        var entry = SubstitutionGraphReverse(head, inner)
        val result = substitution_test_entry(
            b,
            entry,
            glyphs,
            metadata,
            run,
            @{selection = selection, alternate = 1},
            remaining
        )
        val () = inner := reverse_returned(entry)
        prval () = fold@(lookup)
    in
        result
    end else let
        prval () = fold@(lookup)
    in
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
    end
end

fun glyph_pass_reverse{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtReverseLookup,
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    var remaining: WorkLeft = GLYPH_WORK_BUDGET
in
    glyph_pass_reverse_budget(b, lookup, metadata, run, selection, remaining)
end
