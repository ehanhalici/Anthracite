#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "airlock.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"

implement screen_as_is(w, h) = @{density = DENSITY_ONE, w = w, h = h}

implement density_nearest(told) =
    if told < 64 then
        64
    else if told > 512 then
        512
    else
        told

implement density_ratio(d) = n_i2d(d) / 64.0

(* a * b in 64 bits, both far below its end. *)
fn wide_product{a,b:nat | a <= I32_MAX; b <= DENSITY_MAX}(
    a: int(a),
    b: int(b)
):<> [p:nat | p <= 1099511627264] llint(p) = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_nat_bound{I32_MAX,DENSITY_MAX}(pf)
in
    g1int2int_int_llint(a) * g1int2int_int_llint(b)
end

(* A quotient held to where every side and edge lies. *)
fn held_to{top:pos | top <= 1073741824}{v:int}(
    v: llint(v),
    top: int(top)
):<> [n:nat | n <= top] int(n) =
    if v < 0LL then
        0
    else if v > g1int2int_int_llint(top) then
        top
    else
        int_of_llint(v)

implement fitted_side(side, d) = let
    val across = g1int2int_int_llint(side) * 64LL + g1int2int_int_llint(d - 1)
    val n = held_to{PX_MAX}(across / g1int2int_int_llint(d), PX_MAX_VALUE)
in
    if n > 0 then n else 1
end

implement edge_before(v, d) = held_to{1073741824}(wide_product(v, d) / 64LL, 1073741824)

implement edge_after(v, d) = held_to{1073741824}((wide_product(v, d) + 63LL) / 64LL, 1073741824)
