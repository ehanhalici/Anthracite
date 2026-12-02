#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

fun explicit_in{n,m,nb:nat}(
    b: !BufN(nb),
    info: GposPairInfoOf(n),
    sets: !GposPairTable(n, m),
    cache: !OtValueCache(m, m),
    first: int,
    second: int
): GposPairView = let
    val found = ot_coverage_slot_n(b, info.coverage, first)
in
    if found.found then let
        val set = gpos_pair_table_get(sets, found.at)
        val ss = ot_span_lift(set.span)
        val image = bufn_len(b)
    in
        if not(ot_span_in(image, ss)) then let
            val () = println!("event=gpos_pair_query status=rejected reason=set_outside_image")
        in
            gpos_pair_missing()
        end else let
            val r = gpos_pair_search(set.count, b, ss, info.formats.stride, second, 0, set.count)
        in
            if r < 0 then
                gpos_pair_missing()
            else
                gpos_pair_view(cache, set.start + 2 * r, info.formats.progress)
        end
    end else
        gpos_pair_missing()
end

fun class_index{nb:nat}(b: !BufN(nb), info: GposPairInfo, first: int, second: int): int = let
    val a = ot_classdef_value_n(b, info.firstClass, first)
    and c = ot_classdef_value_n(b, info.secondClass, second)
in
    imul(iadd(imul(a, info.secondCount), c), 2)
end

(* The row of a class pair is (c1*secondCount+c2)*2, a product of the font's class values; the
   class tables were validated against the counts at parse and the row is checked once per query. *)
fun classes{n:nat}(
    cache: !OtValueCache(n, n),
    row: [i:int] int(i),
    progress: GposPairProgress
): GposPairView =
    if row >= 0 then (
        if row + 1 < ot_value_cache_count(cache) then
            gpos_pair_view(cache, row, progress)
        else
            gpos_pair_missing()
    ) else
        gpos_pair_missing()

fun query{nb:nat}(b: !BufN(nb), table: !GposPairs, first: int, second: int): GposPairView =
    case+ table of
    | PairGlyphs(info, sets, cache) => explicit_in(b, info, sets, cache, first, second)
    | PairClasses(info, cache) => let
            val c = ot_coverage_index_n(b, info.coverage, first)
        in
            if not(c.found) then
                gpos_pair_missing()
            else
                classes(
                    cache,
                    airlock_int(class_index(b, info, first, second)),
                    info.formats.progress
                )
        end
    | PairNoOpClasses(info) => let
            val c = ot_coverage_index_n(b, info.coverage, first)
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

implement gpos_pair_glyphs(table) =
    case+ table of
    | PairGlyphs(info, sets, cache) => info.glyphs
    | PairClasses(info, cache) => info.glyphs
    | PairNoOpClasses(info) => info.glyphs

implement gpos_pair_query_n(b, table, first, second) = let
    val glyphs = gpos_pair_glyphs(table)
in
    if ilt(first, 0) orelse ige(first, glyphs) orelse ilt(second, 0) orelse ige(second, glyphs) then
        gpos_pair_missing()
    else
        query(b, table, first, second)
end

implement gpos_pair_query(b, table, first, second) = let
    val () = buf_index_borrow(b)
    val r = gpos_pair_query_n(b, table, first, second)
    val () = buf_unindex_borrow(b)
in
    r
end
