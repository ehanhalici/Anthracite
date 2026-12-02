#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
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

fun query{m,n,i,c,nb:nat | i <= n; m <= nb} .<n-i>. (
    index: int(i),
    b: !BufN(nb),
    t: !OtLigationTables(m, n, n),
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &int >> _
): GsubLigatureMatch = let
    val+ OtLigationTables(rows, n, filled) = t
in
    if index = n then
        @{status = LigatureMiss(), result = @{matched = false, glyph = 0, components = 0, rule = 0}}
    else if not(ot_layout_charge(remaining, 1)) then
        @{
            status = LigatureBudget(),
            result = @{matched = false, glyph = 0, components = 0, rule = 0}
        }
    else let
        val info = ot_ligation_tables_get(t, index)
        val r = gsub_ligature_info_query_in{nb,c,m}(b, info, input, count, start, remaining)
    in
        case+ r.status of
        | LigatureHit() => r
        | LigatureBudget() => r
        | LigatureMiss() => query(index + 1, b, t, input, count, start, remaining)
    end
end

implement ot_ligation_tables_query_n{m,n,c,nb}(b, t, input, count, start, remaining) =
    query(0, b, t, input, count, start, remaining)

implement ot_ligation_lookup_query_bound{nb,c,m}(b, t, input, count, start, remaining) = let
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

fun glyphs_of{m:nat}(t: !OtLigationLookupOf(m)): [n:nat] int(n) = let
    val+ OtLigationLookupAt(h, glyphs, maximum, rows) = t
in
    glyphs
end

fun maximum_of{m:nat}(t: !OtLigationLookupOf(m)): [n:nat] int(n) = let
    val+ OtLigationLookupAt(h, glyphs, maximum, rows) = t
in
    maximum
end

fun image_log(): GsubLigatureMatch = let
    val () = println!("event=ligation_lookup status=rejected reason=image_shorter_than_lookup")
in
    @{status = LigatureMiss(), result = @{matched = false, glyph = 0, components = 0, rule = 0}}
end

fun checked{nb,c,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !OtLigationLookupOf(m),
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &int >> _
): GsubLigatureMatch =
    if m <= bufn_capacity(b) then
        ot_ligation_lookup_query_bound{nb,c,m}(b, t, input, count, start, remaining)
    else
        image_log()

implement ot_ligation_lookup_query{nb,c}(b, t, input, count, start, remaining) = let
    val+ OtLigationLookup(m, inner) = t
in
    checked(b, m, inner, input, count, start, remaining)
end

implement ot_ligation_lookup_info(t) = let
    val+ OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_info_of(inner)
end

implement ot_ligation_lookup_glyphs(t) = let
    val+ OtLigationLookup(m, inner) = t
in
    glyphs_of(inner)
end

implement ot_ligation_lookup_maximum(t) = let
    val+ OtLigationLookup(m, inner) = t
in
    maximum_of(inner)
end

implement ot_ligation_lookup_dispose(t) = let
    val+ ~OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_dispose_of(inner)
end
