#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/arith_strict.hats"
#include "data_font/opentype/position/gpos_row.hats"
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
fn explicit_in{nb,m,n,r:nat | m <= nb; r <= SZ_MAX}{w:int}(
    b: !BufN(nb),
    info: GposPairInfoOf(m, n),
    sets: !GposPairTable(m, n, r, w),
    cache: !OtValueCache(r, r),
    first: natLte(65535),
    second: natLte(65535)
):<1> GposPairView = let
    val found = ot_coverage_slot_bound{nb,m}{n}(b, info.coverage, first)
in
    if found.found then let
        val set = gpos_pair_table_get(sets, found.at)
        val sp = set.span
        val r =
            gpos_pair_search(set.count, b, sp, gpos_pair_table_width(sets), second, 0, set.count)
    in
        if r < 0 then
            gpos_pair_missing()
        else
            gpos_pair_view(cache, set.start + 2 * r, info.formats.progress)
    end else
        gpos_pair_missing()
end

(* (c1*secondCount+c2)*2 of three uint16. *)
fn class_index{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    info: GposPairInfo(m),
    first: natLte(65535),
    second: natLte(65535)
):<1> [r:int] llint(r) = let
    val a = ot_classdef_value_bound_at{nb,m}(b, info.firstClass, first)
    and c = ot_classdef_value_bound_at{nb,m}(b, info.secondClass, second)
    val cells = gpos_row(llint_of_any_int(a), info.secondCount, c)
in
    llint_add(cells, cells)
end

(* The row of a class pair is (c1*secondCount+c2)*2, a product of the font's class values; the
   class tables were validated against the counts at parse and the row is checked once per query. *)
fn classes{n:nat | n <= SZ_MAX}{r:int}(
    cache: !OtValueCache(n, n),
    row: llint(r),
    progress: GposPairProgress
):<> GposPairView = let
    val held = ot_value_cache_count(cache)
in
    if held < 1 then
        gpos_pair_missing()
    else if gpos_row_in(row, held - 1) then
        gpos_pair_view(cache, int_of_llint(row), progress)
    else
        gpos_pair_missing()
end

fn query{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposPairsOf(m),
    first: natLte(65535),
    second: natLte(65535)
):<1> GposPairView =
    case+ table of
    | PairGlyphsAt(info, sets, cache) => explicit_in(b, info, sets, cache, first, second)
    | PairClassesAt(info, cache) => let
            val c = ot_coverage_index_bound_at{nb,m}(b, info.coverage, first)
        in
            if not(c.found) then
                gpos_pair_missing()
            else
                classes(cache, class_index{nb,m}(b, info, first, second), info.formats.progress)
        end
    | PairNoOpClassesAt(info) => let
            val c = ot_coverage_index_bound_at{nb,m}(b, info.coverage, first)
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
    if first >= glyphs orelse second >= glyphs then
        gpos_pair_missing()
    else
        query{nb,m}(b, table, first, second)
end
