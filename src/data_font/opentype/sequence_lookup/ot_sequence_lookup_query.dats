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
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"

fun multiple{m,n,i:nat | i <= n; n <= SZ_MAX}{nb:nat | m <= nb} .<n-i>. (
    b: !BufN(nb),
    t: !OtSequenceTables(m, n, n),
    glyph: int,
    i: int(i)
): GsubSequenceView =
    if i < ot_sequence_tables_count(t) then let
        val v = gsub_sequences_query_info_in{nb,m}(b, ot_sequence_tables_get(t, i), glyph)
    in
        if v.matched then
            v
        else
            multiple(b, t, glyph, i + 1)
    end else
        @{matched = false, span = @{offset = 0, length = 0}, count = 0}

fun alternate{m,n,i:nat | i <= n; n <= SZ_MAX}{nb:nat | m <= nb} .<n-i>. (
    b: !BufN(nb),
    t: !OtSequenceTables(m, n, n),
    glyph: int,
    choice: int,
    i: int(i)
): GsubSingleResult =
    if i < ot_sequence_tables_count(t) then let
        val v = gsub_alternate_select_info_in{nb,m}(b, ot_sequence_tables_get(t, i), glyph, choice)
    in
        if v.matched then
            v
        else
            alternate(b, t, glyph, choice, i + 1)
    end else
        @{matched = false, glyph = glyph}

implement ot_multiple_lookup_query_bound{n,m}(b, lookup, glyph) = let
    val+ OtSequenceLookupAt(h, glyphs, t) = lookup
in
    if ilt(glyph, 0) orelse ige(glyph, glyphs) then
        @{matched = false, span = @{offset = 0, length = 0}, count = 0}
    else
        multiple(b, t, glyph, 0)
end

implement ot_alternate_lookup_query_bound{n,m}(b, lookup, glyph, choice) = let
    val+ OtSequenceLookupAt(h, glyphs, t) = lookup
in
    if ilt(glyph, 0) orelse ige(glyph, glyphs) orelse ile(choice, 0) then
        @{matched = false, glyph = glyph}
    else
        alternate(b, t, glyph, choice, 0)
end

implement ot_sequence_lookup_header_of(t) = let
    val+ OtSequenceLookupAt(h, glyphs, tables) = t
in
    h
end

implement ot_sequence_lookup_dispose_of(t) = let
    val+ ~OtSequenceLookupAt(h, glyphs, tables) = t
in
    ot_sequence_tables_dispose(tables)
end

fun glyphs_of{kind:int}{m:nat}(t: !OtSequenceLookupOf(kind, m)): [n:nat] int(n) = let
    val+ OtSequenceLookupAt(h, glyphs, tables) = t
in
    glyphs
end

fun image_log(): GsubSequenceView = let
    val () = println!("event=sequence_lookup status=rejected reason=image_shorter_than_lookup")
in
    @{matched = false, span = @{offset = 0, length = 0}, count = 0}
end

fun multiple_checked{n,m:nat}(
    b: !BufN(n),
    m: int(m),
    lookup: !OtSequenceLookupOf(2, m),
    glyph: int
): GsubSequenceView =
    if m <= bufn_capacity(b) then
        ot_multiple_lookup_query_bound{n,m}(b, lookup, glyph)
    else
        image_log()

fun alternate_checked{n,m:nat}(
    b: !BufN(n),
    m: int(m),
    lookup: !OtSequenceLookupOf(3, m),
    glyph: int,
    choice: int
): GsubSingleResult =
    if m <= bufn_capacity(b) then
        ot_alternate_lookup_query_bound{n,m}(b, lookup, glyph, choice)
    else let
        val v = image_log()
    in
        @{matched = false, glyph = glyph}
    end

implement ot_multiple_lookup_query_n{nb}(b, lookup, glyph) = let
    val+ OtSequenceLookup(m, inner) = lookup
in
    multiple_checked(b, m, inner, glyph)
end

implement ot_alternate_lookup_query_n{nb}(b, lookup, glyph, choice) = let
    val+ OtSequenceLookup(m, inner) = lookup
in
    alternate_checked(b, m, inner, glyph, choice)
end

implement ot_multiple_lookup_query(b, lookup, glyph) = let
    val () = buf_index_borrow(b)
    val r = ot_multiple_lookup_query_n(b, lookup, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ot_alternate_lookup_query(b, lookup, glyph, choice) = let
    val () = buf_index_borrow(b)
    val r = ot_alternate_lookup_query_n(b, lookup, glyph, choice)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ot_sequence_lookup_header(t) = let
    val+ OtSequenceLookup(m, inner) = t
in
    ot_sequence_lookup_header_of(inner)
end

implement ot_sequence_lookup_glyphs(t) = let
    val+ OtSequenceLookup(m, inner) = t
in
    glyphs_of(inner)
end

implement ot_sequence_lookup_dispose(t) = let
    val+ ~OtSequenceLookup(m, inner) = t
in
    ot_sequence_lookup_dispose_of(inner)
end
