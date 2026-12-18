(* The sum of two ints that is itself an int again (a counter word plus a count): computed exactly in
   64 bits, then held to the int range. A result past an end of it stops at that end (clamp: the
   counts of a text are at most its bytes, far inside the int range). *)
#ifndef ANTHRACITE_TEXT_I32_HATS
#define ANTHRACITE_TEXT_I32_HATS

staload "airlock.sats"

fn i32_of_llint_clamped{t:int}(total: llint(t)):<> I32 = let
    val lowest = llint_sub(0LL, 2147483648LL)
in
    if total < lowest then
        int_of_llint(lowest)
    else if total > 2147483647LL then
        2147483647
    else
        int_of_llint(total)
end

fn i32_sum(a: int, b: int):<> I32 =
    i32_of_llint_clamped(llint_add(llint_of_any_int(a), llint_of_any_int(b)))

#endif
