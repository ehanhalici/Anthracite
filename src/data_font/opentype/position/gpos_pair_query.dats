#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/saturating.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "data_font/opentype/position/gpos_pair_sets.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"

(* The search of the set is a proven read: the set was bound to the first m bytes of the image once, at parse. *)
fun explicit_in{nb,m,n,r:nat | m <= nb}(
    b: !BufN(nb),
    info: GposPairInfoOf(m, n),
    sets: !GposPairTable(m, n, r),
    cache: !OtValueCache(r, r),
    first: int,
    second: int
): GposPairView = let
    val found = ot_coverage_slot_bound{nb,m}{n}(b, info.coverage, first)
in
    if found.found then let
        val set = gpos_pair_table_get(sets, found.at)
        val sp = set.span
        val r = gpos_pair_search(set.count, b, sp, info.formats.stride, second, 0, set.count)
    in
        if r < 0 then
            gpos_pair_missing()
        else
            gpos_pair_view(cache, set.start + 2 * r, info.formats.progress)
    end else
        gpos_pair_missing()
end

(* (c1*secondCount+c2)*2 of three uint16, exact in 64 bits and held to the int range: a row past it
   is past every cache: a miss. *)
fun class_index{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    info: GposPairInfo(m),
    first: int,
    second: int
): I32 = let
    val [a:int] a = ot_classdef_value_bound{nb,m}(b, info.firstClass, first)
    and c = ot_classdef_value_bound{nb,m}(b, info.secondClass, second)
    val [k:int] k = info.secondCount
    prval pf = mul_make{a,k}()
    prval () = arith_mul_nat_bound{65535,65535}(pf)
    val cells =
        llint_add(llint_mul(g1int2int_int_llint(a), g1int2int_int_llint(k)), g1int2int_int_llint(c))
in
    i32_clamped(llint_add(cells, cells))
end

(* The row of a class pair is (c1*secondCount+c2)*2, a product of the font's class values; the
   class tables were validated against the counts at parse and the row is checked once per query. *)
fun classes{n:nat}(
    cache: !OtValueCache(n, n),
    row: [i:int] int(i),
    progress: GposPairProgress
): GposPairView =
    if row < 0 then
        gpos_pair_missing()
    else if row < arith_sub(ot_value_cache_count(cache), 1) then
        gpos_pair_view(cache, row, progress)
    else
        gpos_pair_missing()

fun query{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposPairsOf(m),
    first: int,
    second: int
): GposPairView =
    case+ table of
    | PairGlyphsAt(info, sets, cache) => explicit_in(b, info, sets, cache, first, second)
    | PairClassesAt(info, cache) => let
            val c = ot_coverage_index_bound{nb,m}(b, info.coverage, first)
        in
            if not(c.found) then
                gpos_pair_missing()
            else
                classes(cache, class_index{nb,m}(b, info, first, second), info.formats.progress)
        end
    | PairNoOpClassesAt(info) => let
            val c = ot_coverage_index_bound{nb,m}(b, info.coverage, first)
        in
            if not(c.found) then
                gpos_pair_missing()
            else
                @{
                    matched = true,
                    first = ot_value_zero(),
                    second = ot_value_zero(),
                    progress = PairContinueSecond()
                }
        end

implement gpos_pair_glyphs_of(table) =
    case+ table of
    | PairGlyphsAt(info, sets, cache) => info.glyphs
    | PairClassesAt(info, cache) => info.glyphs
    | PairNoOpClassesAt(info) => info.glyphs

implement gpos_pair_query_bound{nb,m}(b, table, first, second) = let
    val glyphs = gpos_pair_glyphs_of(table)
in
    if ilt(first, 0) orelse ige(first, glyphs) orelse ilt(second, 0) orelse ige(second, glyphs) then
        gpos_pair_missing()
    else
        query{nb,m}(b, table, first, second)
end
