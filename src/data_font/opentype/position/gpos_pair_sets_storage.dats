#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_sets.sats"

implement gpos_pair_sets_make(count) = let
    val zero: GposPairSet = @{span = @{offset = 0, length = 0}, count = 0, start = 0, floor = 0}
    val rows = mem_array_make_elt<GposPairSet>(g1int2uint_int_size(count), zero)
in
    GposPairSets(rows, count, 0)
end

implement gpos_pair_sets_count(sets) = let
    val+ GposPairSets(rows, count, filled) = sets
in
    count
end

implement gpos_pair_sets_filled(sets) = let
    val+ GposPairSets(rows, count, filled) = sets
in
    filled
end

(* The next fill count is written as the room that is left less one, which has no upper bound to
   prove: filled < count, both naturals. *)
implement gpos_pair_sets_append(sets, v) = let
    val+ ~GposPairSets(rows, count, filled) = sets
    val () = arrayptr_set_at<GposPairSet>(rows, g1int2uint_int_size(filled), v)
in
    GposPairSets(rows, count, count - ((count - filled) - 1))
end

implement gpos_pair_sets_get(sets, index) = let
    val+ GposPairSets(rows, count, filled) = sets
in
    arrayptr_get_at<GposPairSet>(rows, g1int2uint_int_size(index))
end

implement gpos_pair_sets_dispose(sets) = let
    val+ ~GposPairSets(rows, count, filled) = sets
in
    mem_array_free(rows, i2sz(count))
end

implement gpos_pair_table_make{m,n,r}(count) = let
    val zero: GposPairSetOf(m, r) = @{
        span = @{offset = 0, length = 0},
        count = 0,
        start = 0,
        floor = 0
    }
    val rows = mem_array_make_elt<GposPairSetOf(m,r)>(g1int2uint_int_size(count), zero)
in
    GposPairTable(rows, count)
end

implement gpos_pair_table_put{m,n,r,i}(table, index, value) = let
    val+ GposPairTable(rows, count) = table
in
    arrayptr_set_at<GposPairSetOf(m,r)>(rows, g1int2uint_int_size(index), value)
end

implement gpos_pair_table_get{m,n,r,i}(table, index) = let
    val+ GposPairTable(rows, count) = table
in
    arrayptr_get_at<GposPairSetOf(m,r)>(rows, g1int2uint_int_size(index))
end

implement gpos_pair_table_dispose(table) = let
    val+ ~GposPairTable(rows, count) = table
in
    mem_array_free(rows, i2sz(count))
end
