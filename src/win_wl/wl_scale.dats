#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/event_words.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/quotient.hats"

fn scale_within{s:int}(s: int(s)):<> Scale =
    if s < SCALE_MIN then
        SCALE_MIN
    else if s > SCALE_MAX then
        SCALE_MAX
    else
        s

(* A whole scale in 120ths. *)
fn whole{k:pos}(k: int(k)):<> Scale = if k >= 8 then SCALE_MAX else SCALE_ONE * k

implement scale_of(fractional, surface, screens) =
    if fractional > 0 then
        scale_within(fractional)
    else if surface > 0 then
        whole(surface)
    else if screens > 0 then
        whole(screens)
    else
        SCALE_ONE

(* The quotient by a constant, as a fact the solver can count with: y times it is p, and p is less than y
   below x. *)
propdef QUOTIENT(x:int,y:int) = [q,p:int | q == ndiv(x,y); p <= x; x < p + y] MUL(q, y, p)

prfn quotient_exact{x:nat}{y:pos}(): QUOTIENT(x, y) = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
in
    divmod_elim(pdm)
end

(* A length times a scale is at least the scale. *)
prfn scale_least{l,s,p:int | l >= 1; s >= 0}(pf: MUL(l, s, p)): [p >= s] void = let
    prval rest = mul_make{l - 1,s}()
    prval () = mul_nat_nat_nat(rest)
    prval () = mul_elim(mul_make{1,s}())
    prval () = mul_isfun(mul_distribute2(mul_make{1,s}(), rest), pf)
in
end

implement scaled(length, scale) = let
    val [p:int] (pf | product) = arith_mul_bounded{LOGICAL_MAX,SCALE_MAX}(length, scale)
    prval () = scale_least(pf)
    prval () = mul_elim(quotient_exact{p + 60}{120}())
in
    (product + 60) / 120
end

(* n * 120 and some more, less than a scale, by the scale. *)
fn unscaled_with{n:pos | n <= 65536}{e:nat | e <= SCALE_MAX}(
    n: int(n),
    scale: Scale,
    more: int(e)
):<> Logical = let
    val q = quotient(120 * n + more, scale)
in
    if q < 1 then
        1
    else if q > LOGICAL_MAX then
        LOGICAL_MAX
    else
        q
end

implement unscaled(n, scale) = unscaled_with(n, scale, scale / 2)

implement unscaled_up(n, scale) = unscaled_with(n, scale, scale - 1)

(* A 256th of a logical pixel is scale / 30720 screen pixels. *)
macdef PLACE_PARTS = 30720LL

(* The product of any word and a scale, within 2^41. *)
stadef PLACE_MAX = 2199023255552

fn place_of{w:int | I32_MIN <= w; w <= I32_MAX}{s:nat | s <= SCALE_MAX}(
    place: int(w),
    scale: int(s)
):<> PxRead = let
    prval pf = mul_make{w,s}()
    prval () = arith_mul_bound_lemma{2147483648,1024}(pf)
    val v = llint_mul(g1int2int_int_llint(place), g1int2int_int_llint(scale))
    prval () = mul_elim(pf)
    val pixel = (
        if v >= 0LL then
            llint_ndiv(v, PLACE_PARTS)
        else
            0LL - llint_ndiv(0LL - v + 30719LL, PLACE_PARTS)
    ): [r:int | ~PLACE_MAX <= r; r <= PLACE_MAX] llint(r)
in
    if pixel < 0LL - 2147483647LL then
        event_px_read(arith_neg(2147483647))
    else if pixel > 2147483647LL then
        event_px_read(2147483647)
    else
        event_px_read(int_of_llint(pixel))
end

implement scaled_place(place, scale) = place_of(place.bits, scale)
