#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_work.sats"
staload "font/glyph/substitution/glyph_substitution_apply_contracts.sats"
staload "font/opentype/lookup_holder/ot_sequence_lookup_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"
#include "font/opentype/gsub_sequence_found.hats"

(* A count outside 1..65535 is a glyph-domain rejection; otherwise the lookup is bound to the image. *)
fun ot_sequence_lookup_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): OtSequenceLookupRead(kind) = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_sequence_lookup_parse_bound(b, span, g, domain) of
        | ~SequenceLookupBoundRejected(e) => SequenceLookupRejected(e)
        | ~SequenceLookupBoundAccepted(t) =>
            SequenceLookupAccepted(OtSequenceLookup(bufn_capacity(b), t))
    ) else
        SequenceLookupRejected(ot_error(OtGlyphDomain(), span))
end

(* The lookup was bound to the first m bytes of its image: the one comparison of a query. *)
fun ot_multiple_lookup_query_n{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(2),
    glyph: int
): GsubSequenceView = let
    val+ OtSequenceLookup(m, inner) = lookup
    val g = ot_glyph_domain_of(glyph)
in
    if not(ieq(g, glyph)) then
        gsub_sequence_unmatched()
    else if m <= bufn_capacity(b) then
        ot_multiple_lookup_query_bound(b, inner, g)
    else
        gsub_sequence_unmatched()
end

fun ot_multiple_lookup_query(
    b: !Buf,
    lookup: !OtSequenceLookup(2),
    glyph: int
): GsubSequenceView = let
    val () = buf_index_borrow(b)
    val r = ot_multiple_lookup_query_n(b, lookup, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_alternate_lookup_query_n{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(3),
    glyph: int,
    choice: int
): GsubAlternateResult = let
    val+ OtSequenceLookup(m, inner) = lookup
    val g = airlock_int(glyph)
    and c = airlock_int(choice)
in
    if m <= bufn_capacity(b) then (
        if g < 0 then
            @{found = SequenceMissed(), glyph = g}
        else if g > 65535 then
            @{found = SequenceMissed(), glyph = g}
        else if c < 0 then
            @{found = SequenceMissed(), glyph = g}
        else
            ot_alternate_lookup_query_bound(b, inner, g, c)
    ) else
        @{found = SequenceMissed(), glyph = g}
end

fun ot_alternate_lookup_query(
    b: !Buf,
    lookup: !OtSequenceLookup(3),
    glyph: int,
    choice: int
): GsubAlternateResult = let
    val () = buf_index_borrow(b)
    val r = ot_alternate_lookup_query_n(b, lookup, glyph, choice)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_sequence_lookup_dispose{kind:int}(lookup: OtSequenceLookup(kind)): void = let
    val+ ~OtSequenceLookup(m, inner) = lookup
in
    ot_sequence_lookup_dispose_of(inner)
end

fun multiple_lost{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtSequenceLookupOf(2, m) = let
    val () = ot_substitution_graph_entry_dispose(entry)
in
    anth_die_box()
end

(* The lookup lent to the pass, taken back from its entry. *)
fun multiple_returned{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtSequenceLookupOf(2, m) =
    case+ entry of
    | ~SubstitutionGraphMultiple(h, t) => t
    | ~SubstitutionGraphVacant() => anth_die_box()
    | entry as SubstitutionGraphSingle(_, _) => multiple_lost(entry)
    | entry as SubstitutionGraphAlternate(_, _) => multiple_lost(entry)
    | entry as SubstitutionGraphLigature(_, _) => multiple_lost(entry)
    | entry as SubstitutionGraphReverse(_, _) => multiple_lost(entry)
    | entry as SubstitutionGraphContext(_, _) => multiple_lost(entry)

fun alternate_lost{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtSequenceLookupOf(3, m) = let
    val () = ot_substitution_graph_entry_dispose(entry)
in
    anth_die_box()
end

(* The lookup lent to the pass, taken back from its entry. *)
fun alternate_returned{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtSequenceLookupOf(3, m) =
    case+ entry of
    | ~SubstitutionGraphAlternate(h, t) => t
    | ~SubstitutionGraphVacant() => anth_die_box()
    | entry as SubstitutionGraphSingle(_, _) => alternate_lost(entry)
    | entry as SubstitutionGraphMultiple(_, _) => alternate_lost(entry)
    | entry as SubstitutionGraphLigature(_, _) => alternate_lost(entry)
    | entry as SubstitutionGraphReverse(_, _) => alternate_lost(entry)
    | entry as SubstitutionGraphContext(_, _) => alternate_lost(entry)

fun glyph_pass_multiple{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(2),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ @OtSequenceLookup(image, inner) = lookup
in
    if image <= bufn_capacity(b) then let
        var remaining: WorkLeft = GLYPH_WORK_BUDGET
        val+ OtSequenceLookupAt(head, glyphs, _) = inner
        var entry = SubstitutionGraphMultiple(head, inner)
        val result = substitution_test_entry(
            b,
            entry,
            glyphs,
            metadata,
            run,
            @{selection = selection, alternate = 1},
            remaining
        )
        val () = inner := multiple_returned(entry)
        prval () = fold@(lookup)
    in
        result
    end else let
        prval () = fold@(lookup)
    in
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
    end
end

fun glyph_pass_alternate{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(3),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection,
    choice: Nat
): GlyphPassResult(1) = let
    val+ @OtSequenceLookup(image, inner) = lookup
in
    if image <= bufn_capacity(b) then let
        var remaining: WorkLeft = GLYPH_WORK_BUDGET
        val+ OtSequenceLookupAt(head, glyphs, _) = inner
        var entry = SubstitutionGraphAlternate(head, inner)
        val result = substitution_test_entry(
            b,
            entry,
            glyphs,
            metadata,
            run,
            @{selection = selection, alternate = choice},
            remaining
        )
        val () = inner := alternate_returned(entry)
        prval () = fold@(lookup)
    in
        result
    end else let
        prval () = fold@(lookup)
    in
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
    end
end
