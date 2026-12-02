#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

implement ot_reverse_slot_limits(slot) =
    case+ slot of
    | ReverseSlotVacant() => @{back = 0, input = 1, look = 0}
    | ReverseSlot(t) => let
            val+ GsubReverse(info, c) = t
        in
            @{back = info.back, input = 1, look = info.look}
        end

implement ot_reverse_slot_cost(slot) =
    case+ slot of
    | ReverseSlotVacant() => i2sz(0)
    | ReverseSlot(t) => let
            val+ GsubReverse(info, c) = t
            val+ OtCoverageCache(rows, n, i) = c
        in
            i2sz(n) * sizeof<OtCoverageInfo> +i2sz(1024)
        end

(* The old face for the substitution graph's byte total, which sums llint: the llint product stays the
   checked operation it was, until that caller takes ot_reverse_slot_cost. *)
implement ot_reverse_slot_bytes(slot) =
    case+ slot of
    | ReverseSlotVacant() => 0LL
    | ReverseSlot(t) => let
            val+ GsubReverse(info, c) = t
            val+ OtCoverageCache(rows, n, i) = c
        in
            g0int2int_int_llint(n)
                * g0int2int_int_llint(g0uint2int_size_int(sizeof<OtCoverageInfo>))
                + 1024LL
        end
