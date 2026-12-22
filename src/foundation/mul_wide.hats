(* The product of two uint16 font values, past the int range: exact in 64 bits, where the bound
   lemmas of arith.sats prove it never overflows, then held to the int range. A product past its
   end stops there: the tables that use it compare the result against a cache or budget far below
   that end, so a product held there is a miss as the exact one would be. *)
#ifndef ANTHRACITE_FOUNDATION_MUL_WIDE_HATS
#define ANTHRACITE_FOUNDATION_MUL_WIDE_HATS

staload "airlock.sats"
staload "foundation/arith.sats"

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

#endif
