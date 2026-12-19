#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "data_font/private/ot_filled_table.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"

(* The rows fit the work budget in bytes: the limit is a count of rows, an exact quotient (an
   unsigned division does not overflow). *)
implement ot_value_cache_capacity(count) =
    count >= 0
        andalso g0int2uint_int_size(count)
            <= g0uint_div_size(g0int2uint_int_size(OT_WORK_BUDGET), sizeof<OtValueInfo>)

implement ot_value_cache_make(count) = ot_filled_table_make<OtValueInfo>(count, ot_value_zero())

implement ot_value_cache_count(cache) = ot_filled_table_count<OtValueInfo>(cache)

implement ot_value_cache_filled(cache) = ot_filled_table_filled<OtValueInfo>(cache)

implement ot_value_cache_append(cache, v) = ot_filled_table_append<OtValueInfo>(cache, v)

implement ot_value_cache_get(cache, index) = ot_filled_table_get<OtValueInfo>(cache, index)

implement ot_value_cache_dispose(cache) = ot_filled_table_dispose<OtValueInfo>(cache)
