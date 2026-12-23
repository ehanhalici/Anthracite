#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "data_font/private/ot_filled_table.hats"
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
in
    ot_filled_table_make<GposPairSet>(count, zero)
end

implement gpos_pair_sets_count(sets) = ot_filled_table_count<GposPairSet>(sets)

implement gpos_pair_sets_filled(sets) = ot_filled_table_filled<GposPairSet>(sets)

implement gpos_pair_sets_append(sets, v) = ot_filled_table_append<GposPairSet>(sets, v)

implement gpos_pair_sets_get(sets, index) = ot_filled_table_get<GposPairSet>(sets, index)

implement gpos_pair_sets_dispose(sets) = ot_filled_table_dispose<GposPairSet>(sets)

implement gpos_pair_table_make{m,n,r}{w}(count, width) = let
    val zero: GposPairSetOf(m, r, w) = @{
        span = @{offset = 0, length = 0},
        count = 0,
        start = 0,
        floor = 0
    }
    val rows = mem_array_make_elt<GposPairSetOf(m,r,w)>(g1int2uint_int_size(count), zero)
in
    GposPairTable(rows, count, width)
end

implement gpos_pair_table_put{m,n,r,i}{w}(table, index, value) = let
    val+ GposPairTable(rows, count, width) = table
in
    arrayptr_set_at<GposPairSetOf(m,r,w)>(rows, g1int2uint_int_size(index), value)
end

implement gpos_pair_table_get{m,n,r,i}{w}(table, index) = let
    val+ GposPairTable(rows, count, width) = table
in
    arrayptr_get_at<GposPairSetOf(m,r,w)>(rows, g1int2uint_int_size(index))
end

implement gpos_pair_table_width(table) = let
    val+ GposPairTable(rows, count, width) = table
in
    width
end

implement gpos_pair_table_dispose(table) = let
    val+ ~GposPairTable(rows, count, width) = table
in
    mem_array_free(rows, i2sz(count))
end
