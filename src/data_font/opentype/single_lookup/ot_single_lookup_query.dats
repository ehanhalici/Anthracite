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

fun glyphs_of{m:nat}(lookup: !OtSingleLookupOf(m)): [n:nat] int(n) = let
    val+ OtSingleLookupAt(h, glyphs, t) = lookup
in
    glyphs
end

fun image_log(glyph: int): GsubSingleResult = let
    val () = println!("event=single_lookup status=rejected reason=image_shorter_than_lookup")
in
    @{matched = false, glyph = glyph}
end

fun checked{n,m:nat}(
    b: !BufN(n),
    m: int(m),
    lookup: !OtSingleLookupOf(m),
    glyph: int
): GsubSingleResult =
    if m <= bufn_capacity(b) then
        ot_single_lookup_query_bound{n,m}(b, lookup, glyph)
    else
        image_log(glyph)

implement ot_single_lookup_query_n{nb}(b, lookup, glyph) = let
    val+ OtSingleLookup(m, inner) = lookup
in
    checked(b, m, inner, glyph)
end

implement ot_single_lookup_query(b, lookup, glyph) = let
    val () = buf_index_borrow(b)
    val r = ot_single_lookup_query_n(b, lookup, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ot_single_lookup_header(lookup) = let
    val+ OtSingleLookup(m, inner) = lookup
in
    ot_single_lookup_header_of(inner)
end

implement ot_single_lookup_glyphs(lookup) = let
    val+ OtSingleLookup(m, inner) = lookup
in
    glyphs_of(inner)
end

implement ot_single_lookup_dispose(lookup) = let
    val+ ~OtSingleLookup(m, inner) = lookup
in
    ot_single_lookup_dispose_of(inner)
end
