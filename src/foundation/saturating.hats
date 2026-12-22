(* Sums and differences of two plain ints (font coordinates, search byte counts and offsets,
   panel counters and scroll): computed exactly in 64 bits, where two 32-bit ints never overflow,
   then held to the int range. A result past an end of it stops at that end (clamp: the values
   these add come from fonts and files whose formats keep them far inside the int range, so no
   real input reaches an end; a crafted one is held there instead of stopping the editor). *)
#ifndef ANTHRACITE_FOUNDATION_SATURATING_HATS
#define ANTHRACITE_FOUNDATION_SATURATING_HATS

staload "airlock.sats"

(* What holding the exact value t to the int range answers: t itself inside it, else its near end. *)
stadef HELD(t:int,r:int) =
    (I32_MIN <= t && t <= I32_MAX && r == t)
        || (t < I32_MIN && r == I32_MIN)
        || (t > I32_MAX && r == I32_MAX)

(* An llint held to the int range. *)
fn i32_clamped{t:int}(total: llint(t)):<> [r:int | HELD(t,r)] int(r) = let
    val lowest = llint_sub(0LL, 2147483648LL)
in
    if total < lowest then
        int_of_llint(lowest)
    else if total > 2147483647LL then
        2147483647
    else
        int_of_llint(total)
end

fn saturating_sum{a,b:int | I32_MIN <= a; a <= I32_MAX; I32_MIN <= b; b <= I32_MAX}(
    a: int(a),
    b: int(b)
):<> [r:int | HELD(a + b,r)] int(r) =
    i32_clamped(llint_add(g1int2int_int_llint(a), g1int2int_int_llint(b)))

fn saturating_diff{a,b:int | I32_MIN <= a; a <= I32_MAX; I32_MIN <= b; b <= I32_MAX}(
    a: int(a),
    b: int(b)
):<> [r:int | HELD(a - b,r)] int(r) =
    i32_clamped(llint_sub(g1int2int_int_llint(a), g1int2int_int_llint(b)))

#endif
