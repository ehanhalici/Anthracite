#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_info.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup.sats"

fun query{m,n,i,c,nb:nat | i <= n; m <= nb}{k,s:nat | s < k; k <= c; k <= SZ_MAX} .<n-i>. (
    index: int(i),
    b: !BufN(nb),
    t: !OtLigationTables(m, n, n),
    input: !arrayptr(natLte(65535), c),
    count: int(k),
    start: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatch = let
    val+ OtLigationTables(rows, n, filled) = t
in
    if index = n then
        @{status = LigatureMiss(), result = @{matched = false, glyph = 0, components = 0}}
    else if not(ot_layout_charge(remaining, 1)) then
        @{status = LigatureBudget(), result = @{matched = false, glyph = 0, components = 0}}
    else let
        val info = ot_ligation_tables_get(t, index)
        val r = gsub_ligature_info_query_in{nb,c,m}{k,s}(b, info, input, count, start, remaining)
    in
        case+ r.status of
        | LigatureHit() => r
        | LigatureBudget() => r
        | LigatureTableOutside() => r
        | LigatureOffsetOutside() => r
        | LigatureRuleOutside() => r
        | LigatureMiss() => query(index + 1, b, t, input, count, start, remaining)
    end
end

implement ot_ligation_tables_query_n{m,n,c,nb}{k,s}(b, t, input, count, start, remaining) =
    query(0, b, t, input, count, start, remaining)

implement ot_ligation_lookup_query_bound{nb,c,m}{k,s}(b, t, input, count, start, remaining) = let
    val+ OtLigationLookupAt(h, glyphs, maximum, rows) = t
in
    ot_ligation_tables_query_n(b, rows, input, count, start, remaining)
end

implement ot_ligation_lookup_info_of(t) = let
    val+ OtLigationLookupAt(h, glyphs, maximum, rows) = t
in
    h
end

implement ot_ligation_lookup_dispose_of(t) = let
    val+ ~OtLigationLookupAt(h, glyphs, maximum, rows) = t
in
    ot_ligation_tables_dispose(rows)
end

implement ot_ligation_lookup_glyphs_of(t) = let
    val+ OtLigationLookupAt(h, glyphs, maximum, rows) = t
in
    glyphs
end

implement ot_ligation_lookup_maximum_of(t) = let
    val+ OtLigationLookupAt(h, glyphs, maximum, rows) = t
in
    maximum
end
