staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_work.sats"
staload "font/glyph/substitution/glyph_substitution_apply_contracts.sats"
staload "font/opentype/lookup_holder/ot_ligation_lookup_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"
#include "font/opentype/ot_query_window.hats"
#include "font/opentype/ot_query_glyphs.hats"

(* A count outside 1..65535 is a glyph-domain rejection; otherwise the lookup is bound to the image. *)
fun ot_ligation_lookup_parse{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): OtLigationLookupRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_ligation_lookup_parse_bound(b, span, g) of
        | ~LigationLookupBoundRejected(e) => LigationLookupRejected(e)
        | ~LigationLookupBoundAccepted(t) =>
            LigationLookupAccepted(OtLigationLookup(bufn_capacity(b), t))
    ) else
        LigationLookupRejected(ot_error(OtGlyphDomain(), span))
end

(* The lookup was bound to the first m bytes of its image: the one comparison of a query. *)
fun ot_ligation_lookup_query{nb,c:nat}(
    b: !BufN(nb),
    t: !OtLigationLookup,
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &WorkLeft >> WorkLeft
): GsubLigatureMatch = let
    val+ OtLigationLookup(m, inner) = t
in
    if m <= bufn_capacity(b) then (
        case+ ot_query_window(input, count, start) of
        | ~OtQueryWindowFits(k, s) => let
                val glyphs = ot_query_glyphs(input, k)
                val r = ot_ligation_lookup_query_bound(b, inner, glyphs, k, s, remaining)
                val () = mem_array_free<natLte(65535)>(glyphs, i2sz(k))
            in
                r
            end
        | ~OtQueryWindowOutside() => @{
                status = LigatureMiss(),
                result = @{matched = false, glyph = 0, components = 0}
            }
    ) else
        @{status = LigatureMiss(), result = @{matched = false, glyph = 0, components = 0}}
end

fun ot_ligation_lookup_info(t: !OtLigationLookup): OtLookupInfo(1) = let
    val+ OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_info_of(inner)
end

fun ot_ligation_lookup_glyphs(t: !OtLigationLookup): [n:nat] int(n) = let
    val+ OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_glyphs_of(inner)
end

fun ot_ligation_lookup_maximum(t: !OtLigationLookup): [n:nat] int(n) = let
    val+ OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_maximum_of(inner)
end

fun ot_ligation_lookup_dispose(t: OtLigationLookup): void = let
    val+ ~OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_dispose_of(inner)
end

fun ligation_lost{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtLigationLookupOf(m) = let
    val () = ot_substitution_graph_entry_dispose(entry)
in
    anth_die_box()
end

(* The lookup lent to the pass, taken back from its entry. *)
fun ligation_returned{m:nat}(entry: OtSubstitutionGraphEntryOf(m)): OtLigationLookupOf(m) =
    case+ entry of
    | ~SubstitutionGraphLigature(h, t) => t
    | ~SubstitutionGraphVacant() => anth_die_box()
    | entry as SubstitutionGraphSingle(_, _) => ligation_lost(entry)
    | entry as SubstitutionGraphMultiple(_, _) => ligation_lost(entry)
    | entry as SubstitutionGraphAlternate(_, _) => ligation_lost(entry)
    | entry as SubstitutionGraphReverse(_, _) => ligation_lost(entry)
    | entry as SubstitutionGraphContext(_, _) => ligation_lost(entry)

fun glyph_pass_ligation{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtLigationLookup,
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ @OtLigationLookup(image, inner) = lookup
in
    if image <= bufn_capacity(b) then let
        var remaining: WorkLeft = GLYPH_WORK_BUDGET
        val+ OtLigationLookupAt(head, glyphs, _, _) = inner
        var entry = SubstitutionGraphLigature(head, inner)
        val result = substitution_test_entry(
            b,
            entry,
            glyphs,
            metadata,
            run,
            @{selection = selection, alternate = 1},
            remaining
        )
        val () = inner := ligation_returned(entry)
        prval () = fold@(lookup)
    in
        result
    end else let
        prval () = fold@(lookup)
    in
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
    end
end
