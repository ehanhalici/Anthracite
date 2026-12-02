#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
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
implement ot_anchor_cache_capacity(count) =
    count >= 0
        andalso g0int2uint_int_size(count)
            <= g0uint_div_size(g0int2uint_int_size(OT_WORK_BUDGET), sizeof<OtAnchorSlot>)

implement ot_anchor_missing() = let
    val a = ot_adjustment_absent()
in
    @{
        kind = AnchorMissing(),
        anchor = @{kind = AnchorCoordinates(), x = 0, y = 0, point = 0, dx = a, dy = a}
    }
end

implement ot_anchor_cache_make(count) = let
    val rows = mem_array_make_elt<OtAnchorSlot>(g1int2uint_int_size(count), ot_anchor_missing())
in
    OtAnchorCache(rows, count, 0)
end

implement ot_anchor_cache_count(cache) = let
    val+ OtAnchorCache(rows, count, filled) = cache
in
    count
end

implement ot_anchor_cache_filled(cache) = let
    val+ OtAnchorCache(rows, count, filled) = cache
in
    filled
end

(* The next fill count is written as the room that is left less one, which has no upper bound to
   prove: filled < count, both naturals. *)
implement ot_anchor_cache_append(cache, v) = let
    val+ ~OtAnchorCache(rows, count, filled) = cache
    val () = arrayptr_set_at<OtAnchorSlot>(rows, g1int2uint_int_size(filled), v)
in
    OtAnchorCache(rows, count, count - ((count - filled) - 1))
end

implement ot_anchor_cache_get(cache, index) = let
    val+ OtAnchorCache(rows, count, filled) = cache
in
    arrayptr_get_at<OtAnchorSlot>(rows, g1int2uint_int_size(index))
end

implement ot_anchor_cache_dispose(cache) = let
    val+ ~OtAnchorCache(rows, count, filled) = cache
in
    mem_array_free(rows, i2sz(count))
end
