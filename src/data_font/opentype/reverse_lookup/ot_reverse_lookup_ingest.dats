#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

fun merged(a: OtContextLimits, b: OtContextLimits): OtContextLimits =
    @{back = imax(a.back, b.back), input = 1, look = imax(a.look, b.look)}

fun read{nb:nat}{n,k:nat | k + n <= 65535} .<n>. (
    left: int(n),
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    xs: list_vt(OtReverseSlotOf(nb), k),
    count: int(k),
    limits: &OtContextLimits >> OtContextLimits,
    remaining: size_t
): OtReverseSlotsRead(nb) =
    if left = 0 then
        ReverseSlotsAccepted(ot_reverse_slots_make(xs, count))
    else
        case+ ot_reverse_slot_parse_bound(b, h, glyphs, left - 1) of
        | ~ReverseSlotBoundRejected(e) => let
                val () = ot_reverse_slot_of_list_dispose(xs)
            in
                ReverseSlotsRejected(e)
            end
        | ~ReverseSlotBoundAccepted(slot) => let
                val cost = ot_reverse_slot_of_cost(slot)
                val () = limits := merged(limits, ot_reverse_slot_of_limits(slot))
            in
                if cost > remaining then let
                    val () = ot_reverse_slot_of_dispose(slot)
                    and () = ot_reverse_slot_of_list_dispose(xs)
                in
                    ReverseSlotsRejected(ot_error(OtCapacity(), h.span))
                end else
                    read(
                        left - 1,
                        b,
                        h,
                        glyphs,
                        list_vt_cons(slot, xs),
                        count + 1,
                        limits,
                        remaining - cost
                    )
            end

(* The subtable count is a uint16 in the header's type. *)
implement ot_reverse_slots_read(b, h, glyphs, limits) = let
    val n = h.count
in
    read(n, b, h, glyphs, list_vt_nil(), 0, limits, i2sz(OT_WORK_BUDGET))
end
