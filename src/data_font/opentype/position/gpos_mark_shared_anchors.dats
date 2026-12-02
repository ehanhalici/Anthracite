#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"

(* The mark records are the array's own (its type): their anchor offsets end at the count word and
   the records, which is the floor. *)
implement gpos_mark_anchors{n,m,a}(b, array, count) =
    if not(ot_anchor_cache_capacity(count)) then
        AnchorCacheRejected(ot_error(OtCapacity(), array))
    else let
        var fields: Buf = gpos_mark_record_fields(count)
        val read = ot_anchor_cache_read_at(b, array, fields, 2 + 4 * count, AnchorRequired())
        val () = buf_free(fields)
    in
        read
    end

(* The floor is tested against the array (the lift is airlock_int, the comparisons are the face's own). *)
fun attachment_read{n,m,g:nat | m <= n}{k:nat}(
    b: !BufN(n),
    array: GposTargetArrayOf(m, g),
    count: int(k),
    floor0: int
): OtAnchorCacheRead = let
    val floor = airlock_int(floor0)
in
    if floor < 0 then
        AnchorCacheRejected(ot_error(OtBounds(), array))
    else if floor > array.length then
        AnchorCacheRejected(ot_error(OtBounds(), array))
    else let
        var fields: Buf = gpos_attachment_fields(count)
        val read = ot_anchor_cache_read_at(b, array, fields, floor, AnchorOptional())
        val () = buf_free(fields)
    in
        read
    end
end

implement gpos_attachment_anchors{n,m,g}(b, array, count, floor) =
    if not(ot_anchor_cache_capacity(count)) then
        AnchorCacheRejected(ot_error(OtCapacity(), array))
    else
        case+ nat_ix(count) of
        | ~None_vt() => let
                val () = println!("event=gpos_mark_anchors status=rejected reason=negative_count")
            in
                AnchorCacheRejected(ot_error(OtBounds(), array))
            end
        | ~Some_vt(k) => attachment_read{n,m,g}(b, array, k, floor)
