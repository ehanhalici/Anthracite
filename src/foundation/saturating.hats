(* Sums and differences of two plain ints (font coordinates, search byte counts and offsets,
   panel counters and scroll): computed exactly in 64 bits, where two 32-bit ints never overflow,
   then held to the int range. A result past an end of it stops at that end (clamp: the values
   these add come from fonts and files whose formats keep them far inside the int range, so no
   real input reaches an end; a crafted one is held there instead of stopping the editor). *)
#ifndef ANTHRACITE_FOUNDATION_SATURATING_HATS
#define ANTHRACITE_FOUNDATION_SATURATING_HATS

staload "airlock.sats"

(* An llint held to the int range. *)
fn i32_clamped{t:int}(total: llint(t)):<> I32 = let
    val lowest = llint_sub(0LL, 2147483648LL)
in
    if total < lowest then
        int_of_llint(lowest)
    else if total > 2147483647LL then
        2147483647
    else
        int_of_llint(total)
end

fn saturating_sum(a: int, b: int):<> I32 =
    i32_clamped(llint_add(llint_of_any_int(a), llint_of_any_int(b)))

fn saturating_diff(a: int, b: int):<> I32 =
    i32_clamped(llint_sub(llint_of_any_int(a), llint_of_any_int(b)))

(* Half of a + b rounded toward zero, as C divides: exact, the sum never leaves 64 bits. *)
fn half_sum_toward_zero(a: int, b: int):<> I32 = let
    val total = llint_add(llint_of_any_int(a), llint_of_any_int(b))
in
    if total >= 0LL then
        int_of_llint(llint_ndiv(total, 2LL))
    else
        int_of_llint(llint_sub(0LL, llint_ndiv(llint_sub(0LL, total), 2LL)))
end

#endif
