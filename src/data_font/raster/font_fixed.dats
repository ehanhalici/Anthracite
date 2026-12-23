#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"

(* FreeType's fixed-point arithmetic (font_fixed.sats). *)
staload "data_font/raster/font_fixed.sats"

(* The magnitude m rounded to a multiple of 2^16 and shifted down 16 bits: (m + 0x8000) >> 16,
   at most R when m <= 2^16 R (65536 q <= m + 32768 <= 65536 R + 32768). *)
fn shift16_half_up{R:nat | R <= FX_PRODUCT_MAX}{m:nat | m <= FX_PRODUCT_MAX; m <= 65536 * R}(
    m: llint(m)
):<> [q:nat | q <= R] llint(q) = let
    prval () = quotient_mul_le{m + 32768}{65536}()
in
    (m + 32768LL) / 65536LL
end

implement ft_mulfix{A,B,R}{a,b}(a, b) = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_bound_lemma{A,B}(pf)
    val ab = a * b
in
    if ab >= 0LL then
        shift16_half_up{R}(ab)
    else
        0LL - shift16_half_up{R}(0LL - ab)
end

(* FT_MOVE_SIGN: the magnitude of a value within -A .. A. *)
fn magnitude{A:nat | A <= FX_PRODUCT_MAX}{v:int | ~A <= v; v <= A}(
    v: llint(v)
):<> [u:nat | u <= A] llint(u) = if v >= 0LL then v else 0LL - v

(* The sign FT_MOVE_SIGN leaves on a quotient. *)
datatype FxSign =
      FxPositive
    | FxNegative

fn sign_flip(s: FxSign):<> FxSign =
    case+ s of
    | FxPositive() => FxNegative()
    | FxNegative() => FxPositive()

fn sign_of{v:int}(v: llint(v)):<> FxSign = if v < 0LL then FxNegative() else FxPositive()

(* Negative when exactly one of a and b is. *)
fn product_sign{a,b:int}(a: llint(a), b: llint(b)):<> FxSign =
    if a < 0LL then
        sign_flip(sign_of(b))
    else
        sign_of(b)

(* The natural quotient n / d rounded as the dividend was (d > 0), or 0x7FFFFFFF for d = 0, then
   given its sign. *)
fn signed_quotient{R:nat | 2147483647 <= R; R <= FX_PRODUCT_MAX}{n,d:nat | n <= R}(
    n: llint(n),
    d: llint(d),
    sign: FxSign
):<> Fx(R) = let
    val q = (
        if d > 0LL then let
            prval () = quotient_le{n,d}()
        in
            n / d
        end else
            2147483647LL
    ): [q:nat | q <= R] llint(q)
in
    case+ sign of
    | FxPositive() => q
    | FxNegative() => 0LL - q
end

implement fx_mul{A,B}{a,b}(a, b) = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_bound_lemma{A,B}(pf)
in
    a * b
end

implement ft_divfix{A,B,R}{a,b}(a, b) = let
    val ua = magnitude{A}(a)
    val ub = magnitude{B}(b)
in
    signed_quotient{R}(ua * 65536LL + ub / 2LL, ub, product_sign(a, b))
end

implement ft_muldiv{A,B,C,R}{a,b,c}(a, b, c) = let
    val [ua:int] ua = magnitude{A}(a)
    val [ub:int] ub = magnitude{B}(b)
    val uc = magnitude{C}(c)
    prval pf = mul_make{ua,ub}()
    prval () = arith_mul_nat_bound{A,B}(pf)
    val ab_sign = product_sign(a, b)
    val sign = if c < 0LL then sign_flip(ab_sign) else ab_sign
in
    signed_quotient{R}(ua * ub + uc / 2LL, uc, sign)
end

(* floor(x / d) of a natural x: the natural quotient. *)
fn floor_nat{x:nat}{d:pos}(x: int(x), d: int(d)):<> [p:int | d * p <= x; x < d * p + d] int(p) = let
    prval [q:int,r:int] pdm = divmod_istot{x,d}()
    prval () = divmod_mul_elim(pdm)
in
    arith_ndiv(x, d)
end

(* floor(x / d) of a negative x: with y = -(x + 1) = q d + r, it is -q - 1 (x = -q d - r - 1 lies
   in [-(q + 1) d, -q d)). *)
fn floor_neg{x:int | I32_MIN <= x; x < 0}{d:pos}(
    x: int(x),
    d: int(d)
):<> [p:int | d * p <= x; x < d * p + d] int(p) = let
    val y = ~(x + 1)
    prval [q:int,r:int] pdm = divmod_istot{~(x + 1),d}()
    prval () = divmod_mul_elim(pdm)
    prval () = quotient_le{~(x + 1),d}()
    val q = arith_ndiv(y, d)
    prval pq = mul_make{q,d}()
    prval pn = mul_negate(mul_add_const{1}(pq))
    prval () = mul_elim(mul_commute(pn))
in
    ~q - 1
end

implement ft_floor_div{x}{d}(x, d) =
    if x >= 0 then
        floor_nat(x, d)
    else
        floor_neg(x, d)

implement ft_pix_floor(x) = ft_floor_div(x, 64)

implement ft_pix_ceil(x) = ft_floor_div(x + 63, 64)

implement ft_pix_round(x) = ft_floor_div(x + 32, 64)

(* The mean of a root t and of v / t rounded up, over and over: from above the root it only falls,
   and stops on it or one below it. *)
fun sqrt_descend{v,t:pos | v <= FX_PRODUCT_MAX; t <= 16777216} .<t>. (
    v: llint(v),
    t: llint(t)
):<> [r:nat | r <= 16777217] llint(r) = let
    prval () = quotient_le{v - 1,t}()
    val next = (t + (v - 1LL) / t + 1LL) / 2LL
in
    if next > t then
        t + 1LL
    else if next = t then
        t
    else
        sqrt_descend(v, next)
end

implement ft_sqrt_fixed(v) = sqrt_descend(65536LL * v, 16777216LL)
