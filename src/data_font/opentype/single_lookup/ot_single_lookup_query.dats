#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"

fun query{m,n,i:nat | i <= n; n <= SZ_MAX}{nb:nat | m <= nb} .<n-i>. (
    b: !BufN(nb),
    t: !OtSingleTables(m, n, n),
    glyph: int,
    i: int(i)
): GsubSingleResult =
    if i < ot_single_tables_count(t) then let
        val result = gsub_single_query_bound{nb,m}(b, ot_single_tables_get(t, i), glyph)
    in
        if result.matched then
            result
        else
            query(b, t, glyph, i + 1)
    end else
        @{matched = false, glyph = glyph}

implement ot_single_lookup_query_bound{n,m}(b, lookup, glyph) = let
    val+ OtSingleLookupAt(h, glyphs, t) = lookup
in
    if ilt(glyph, 0) orelse ige(glyph, glyphs) then
        @{matched = false, glyph = glyph}
    else
        query(b, t, glyph, 0)
end

implement ot_single_lookup_header_of(lookup) = let
    val+ OtSingleLookupAt(h, glyphs, t) = lookup
in
    h
end

implement ot_single_lookup_dispose_of(lookup) = let
    val+ ~OtSingleLookupAt(h, glyphs, t) = lookup
in
    ot_single_tables_dispose(t)
end

implement ot_single_lookup_glyphs_of(lookup) = let
    val+ OtSingleLookupAt(h, glyphs, t) = lookup
in
    glyphs
end
