(* Products past the int range of font values (two uint16, or an int and a uint16): exact in 64
   bits, where the bound lemmas of arith.sats prove they never overflow, then held to the int range
   (foundation/saturating.hats). A product past an end of it stops at that end: the tables that
   use these compare the result against a cache or budget far below either end, so a product held
   there is a miss as the exact one would be. *)
#ifndef ANTHRACITE_FOUNDATION_MUL_WIDE_HATS
#define ANTHRACITE_FOUNDATION_MUL_WIDE_HATS

staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/saturating.hats"

(* The product of two uint16, at most 65535 * 65535: never negative, so only its top is held. *)
fn mul_wide_clamped{a,b:nat | a <= 65535; b <= 65535}(
    a: int(a),
    b: int(b)
):<> [r:nat | r <= I32_MAX] int(r) = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_nat_bound{65535,65535}(pf)
    val product = llint_mul(g1int2int_int_llint(a), g1int2int_int_llint(b))
in
    if product > 2147483647LL then
        2147483647
    else
        int_of_llint(product)
end

(* The product of any int and a uint16: either sign, held to the int range at both ends. *)
fn mul_wide_clamped_signed{b:nat | b <= 65535}(a: int, b: int(b)):<> I32 = let
    val [t:int] t = llint_of_any_int(a)
    prval pf = mul_make{t,b}()
    prval () = arith_mul_bound_lemma{2147483648,65535}(pf)
in
    i32_clamped(llint_mul(t, g1int2int_int_llint(b)))
end

#endif
