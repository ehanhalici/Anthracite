#include "data_font/opentype/reverse_lookup/ot_reverse_lookup_internal.hats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"

fn table_limits{m:nat}(t: !GsubReverseOf(m)):<> OtContextLimits = let
    val+ GsubReverseAt(info, main, c) = t
in
    @{back = info.back, input = 1, look = info.look}
end

fn table_rows{m:nat}(t: !GsubReverseOf(m)):<> Sz = let
    val+ GsubReverseAt(info, main, c) = t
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

(* The byte form for the substitution graph's total (foundation/mem_bytes.sats): a natural row count
   times the row size, so no clamp of mem_bytes_array or mem_bytes_add ever applies. *)
implement ot_reverse_slot_of_bytes(slot) =
    case+ slot of
    | ReverseSlotVacantAt() => 0LL
    | ReverseSlotAt(t) =>
        mem_bytes_add(mem_bytes_array(table_rows(t), sizeof<OtCoverageInfo>), 1024LL)
