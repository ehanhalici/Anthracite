#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

fun table_limits{m:nat}(t: !GsubReverseOf(m)): OtContextLimits = let
    val+ GsubReverseAt(info, c) = t
in
    @{back = info.back, input = 1, look = info.look}
end

fun table_rows{m:nat}(t: !GsubReverseOf(m)): [n:nat] int(n) = let
    val+ GsubReverseAt(info, c) = t
    val+ OtCoverageCache(rows, n, i) = c
in
    n
end

implement ot_reverse_slot_of_limits(slot) =
    case+ slot of
    | ReverseSlotVacantAt() => @{back = 0, input = 1, look = 0}
    | ReverseSlotAt(t) => table_limits(t)

implement ot_reverse_slot_of_cost(slot) =
    case+ slot of
    | ReverseSlotVacantAt() => i2sz(0)
    | ReverseSlotAt(t) => i2sz(table_rows(t)) * sizeof<OtCoverageInfo> +i2sz(1024)

(* The llint form for the substitution graph's byte total, which sums llint: the llint product stays the
   checked operation it was, until that caller takes the size_t cost. *)
implement ot_reverse_slot_of_bytes(slot) =
    case+ slot of
    | ReverseSlotVacantAt() => 0LL
    | ReverseSlotAt(t) => let
            val n = table_rows(t)
        in
            g0int2int_int_llint(n)
                * g0int2int_int_llint(g0uint2int_size_int(sizeof<OtCoverageInfo>))
                + 1024LL
        end
