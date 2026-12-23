#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"

fun multiple{m,n,i:nat | i <= n; n <= SZ_MAX}{nb:nat | m <= nb} .<n-i>. (
    b: !BufN(nb),
    t: !OtSequenceTables(m, n, n),
    glyph: natLte(65535),
    i: int(i)
):<1> GsubSequenceViewOf(nb) =
    if i < ot_sequence_tables_count(t) then let
        val v = gsub_sequences_query_info_in{nb,m}(b, ot_sequence_tables_get(t, i), glyph)
    in
        case+ v.found of
        | SequenceMissed() => multiple(b, t, glyph, i + 1)
        | SequenceMatched() => v
        | SequenceOutside() => v
    end else
        gsub_sequence_refused{nb}(SequenceMissed())

fun alternate{m,n,i:nat | i <= n; n <= SZ_MAX}{nb:nat | m <= nb} .<n-i>. (
    b: !BufN(nb),
    t: !OtSequenceTables(m, n, n),
    glyph: natLte(65535),
    choice: Nat,
    i: int(i)
):<1> GsubAlternateResult =
    if i < ot_sequence_tables_count(t) then let
        val v = gsub_alternate_select_info_in{nb,m}(b, ot_sequence_tables_get(t, i), glyph, choice)
    in
        case+ v.found of
        | SequenceMissed() => alternate(b, t, glyph, choice, i + 1)
        | SequenceMatched() => v
        | SequenceOutside() => v
    end else
        @{found = SequenceMissed(), glyph = glyph}

implement ot_multiple_lookup_query_bound{n,m}(b, lookup, glyph) = let
    val+ OtSequenceLookupAt(h, glyphs, t) = lookup
in
    if glyph >= glyphs then
        gsub_sequence_refused{n}(SequenceMissed())
    else
        multiple(b, t, glyph, 0)
end

implement ot_alternate_lookup_query_bound{n,m}(b, lookup, glyph, choice) = let
    val+ OtSequenceLookupAt(h, glyphs, t) = lookup
in
    if glyph >= glyphs orelse choice = 0 then
        @{found = SequenceMissed(), glyph = glyph}
    else
        alternate(b, t, glyph, choice, 0)
end

implement ot_sequence_lookup_dispose_of(t) = let
    val+ ~OtSequenceLookupAt(h, glyphs, tables) = t
in
    ot_sequence_tables_dispose(tables)
end
