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
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"

(* The slots fit the work budget in bytes: the limit is a count of slots, an exact quotient (an
   unsigned division does not overflow). *)
implement ot_anchor_cache_capacity{c}(count) =
    if count < 0 then
        false
    else if g0int2uint_int_size(count)
        <= g0uint_div_size(g0int2uint_int_size(OT_WORK_BUDGET), sizeof<OtAnchorSlot>)
    then
        true
    else
        false

implement ot_anchor_missing() = let
    val a = ot_adjustment_absent()
in
    @{
        kind = AnchorMissing(),
        anchor = @{kind = AnchorCoordinates(), x = 0, y = 0, point = 0, dx = a, dy = a}
    }
end

implement ot_anchor_cache_make(count) =
    ot_filled_table_make<OtAnchorSlot>(count, ot_anchor_missing())

implement ot_anchor_cache_count(cache) = ot_filled_table_count<OtAnchorSlot>(cache)

implement ot_anchor_cache_filled(cache) = ot_filled_table_filled<OtAnchorSlot>(cache)

implement ot_anchor_cache_append(cache, v) = ot_filled_table_append<OtAnchorSlot>(cache, v)

implement ot_anchor_cache_get(cache, index) = ot_filled_table_get<OtAnchorSlot>(cache, index)

implement ot_anchor_cache_dispose(cache) = ot_filled_table_dispose<OtAnchorSlot>(cache)
