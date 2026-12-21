#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

fn merged(a: OtContextLimits, b: OtContextLimits):<> OtContextLimits =
    @{back = max(a.back, b.back), input = 1, look = max(a.look, b.look)}

fun read{nb:nat}{n,k:nat | k + n <= 65535}{r:nat | r <= OT_WORK_MAX} .<n>. (
    left: int(n),
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    xs: list_vt(OtReverseSlotOf(nb), k),
    count: int(k),
    limits: &OtContextLimits >> OtContextLimits,
    remaining: int(r)
):<1> OtReverseSlotsRead(nb) =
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
                val left_after = ot_reverse_slot_of_charge(slot, remaining)
                val () = limits := merged(limits, ot_reverse_slot_of_limits(slot))
            in
                if left_after < 0 then let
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
                        left_after
                    )
            end

(* The subtable count is a uint16 in the header's type. *)
implement ot_reverse_slots_read(b, h, glyphs, limits) = let
    val n = h.count
in
    read(n, b, h, glyphs, list_vt_nil(), 0, limits, OT_WORK_BUDGET)
end
