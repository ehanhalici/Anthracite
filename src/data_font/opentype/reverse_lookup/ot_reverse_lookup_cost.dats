#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"

fn table_limits{m:nat}(t: !GsubReverseOf(m)):<> OtContextLimits = let
    val+ GsubReverseAt(info, c) = t
in
    @{back = info.back, input = 1, look = info.look}
end

fn table_rows{m:nat}(t: !GsubReverseOf(m)):<> Sz = let
    val+ GsubReverseAt(info, c) = t
    val+ OtCoverageCache(rows, n, i) = c
in
    n
end

implement ot_reverse_slot_of_limits(slot) =
    case+ slot of
    | ReverseSlotVacantAt() => @{back = 0, input = 1, look = 0}
    | ReverseSlotAt(t) => table_limits(t)

(* The rows fit the budget that is left once the overhead is paid: the count is compared with the
   exact quotient of what remains by the row size, so the product that is subtracted is at most what
   remains and no product beyond an int is ever formed. *)
fn charge{n:nat}{r:nat | r <= OT_WORK_MAX}(
    n: int(n),
    remaining: int(r)
):<> [q:int | q == ~1 || (0 <= q && q <= r)] int(q) = let
    val overhead: int(OT_SLOT_OVERHEAD) = 1024
    val row: int(OT_COVERAGE_ROW_BYTES) = 24
in
    if remaining < overhead then
        ~1
    else let
        val room = remaining - overhead
    in
        if n > room / row then ~1 else room - n * row
    end
end

implement ot_reverse_slot_of_charge(slot, remaining) =
    case+ slot of
    | ReverseSlotVacantAt() => remaining
    | ReverseSlotAt(t) => charge(table_rows(t), remaining)

(* The llint form for the substitution graph's byte total, which sums llint: the llint product stays the
   checked operation it was, until that caller takes a proven total. *)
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
