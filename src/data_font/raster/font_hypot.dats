#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"

staload "data_font/raster/font_hypot.sats"

(* One pseudorotation shifts by i = 1 .. 22: the divisor is 2 h with h = 2^(i - 1), the rounding
   term FreeType calls b. *)
stadef HYPOT_LAST_HALF = 2097152

macdef HYPOT_LAST_HALF_VALUE = 2097152LL

(* The scaled vector's larger component is at least 2^29 and below 2^30 (FT_TRIG_SAFE_MSB). *)
stadef HYPOT_SCALED_MIN = 536870912
stadef HYPOT_SCALED_END = 1073741824

macdef HYPOT_SCALED_MIN_VALUE = 536870912

(* FT_TRIG_SCALE, the shrink factor 0.858785336480436 of 22 pseudorotations times 2^32. *)
macdef HYPOT_SHRINK = 3688454934LL

(* x is below q times d: what quotient_lt asks for to bound x / d by q. *)
propdef OVER(q:int,d:int,x:int) = [w:int | w > x] MUL(q, d, w)

stadef GROWS(m:int,h:int,t:int,f:int,z:int) = h >= 1 && 2 * f + 1 >= t && z >= m
stadef TURNS(m:int,h:int,t:int,x:int) = m >= 2 && h >= 1 && t >= 1 && x <= 2 * m + 2 * h - 1 - t
stadef HALVES(m:int,h:int,t:int,n:int,z:int) = h >= 1 && 2 * n >= t && z >= m

(* The share (y + h) / 2h of a component within m stays at or below ft/2 + 1 for a bound t of 2m / 2h:
   what x grows by in one rotation. *)
prfn grows{m,h,t,f,z:nat | GROWS(m,h,t,f,z)}(pt: MUL(t, h, z)): OVER(f + 2, 2 * h, m + h) = let
    prval pslack = mul_make{2 * f + 1 - t,h}()
    prval () = mul_nat_nat_nat(pslack)
    prval pall = mul_distribute2(pt, pslack)
    prval pf = mul_make{f,h}()
    prval pdouble = mul_distribute2(pf, pf)
    prval pone = mul_make{1,h}()
    prval () = mul_elim(pone)
    prval psum = mul_distribute2(pdouble, pone)
    prval () = mul_isfun(psum, pall)
    prval ptwo = mul_make{2,h}()
    prval () = mul_elim(ptwo)
    prval phalf = mul_distribute2(pf, ptwo)
in
    mul_distribute(phalf, phalf)
end

(* The share (x + h) / 2h of the x axis stays at or below m: what y moves by, never past the other
   side of the axis by more than m. *)
prfn turns{m,h,t,x:nat | TURNS(m,h,t,x)}(): OVER(m + 1, 2 * h, x + h) = let
    prval pthree = mul_make{3,h - 1}()
    prval () = mul_elim(pthree)
    prval prest = mul_make{m - 2,h - 1}()
    prval () = mul_nat_nat_nat(prest)
    prval psum = mul_distribute2(pthree, prest)
    prval pone = mul_make{m + 1,1}()
    prval () = mul_elim(pone)
    prval pall = mul_distribute(psum, pone)
in
    mul_distribute(pall, pall)
end

(* The bound of the next rotation: t' = ceil(t / 2) over twice the half. *)
prfn halves{m,h,t,n,z:nat | HALVES(m,h,t,n,z)}(pt: MUL(t, h, z)): OVER(n, 2 * h, m - 1) = let
    prval pslack = mul_make{2 * n - t,h}()
    prval () = mul_nat_nat_nat(pslack)
    prval pall = mul_distribute2(pt, pslack)
    prval pn = mul_make{n,h}()
    prval pdouble = mul_distribute2(pn, pn)
    prval () = mul_isfun(pdouble, pall)
in
    mul_distribute(pn, pn)
end

(* The pseudorotations of ft_trig_pseudo_polarize from the one of half h on: x only grows, by at
   most half of what is left of its bound (t), and y stays within m of the axis. FreeType's
   arithmetic shifts of the negative y are the natural quotients of its magnitude: with an odd
   divisor step, -((-y + h - 1) / 2h) is (y + h) >> i. *)
fun rotate
    {m,f:nat}
    {h,t,x,z:nat |
        2 <= m;
        m < HYPOT_SCALED_END;
        1 <= h;
        h <= 2 * HYPOT_LAST_HALF;
        1 <= t;
        t <= 2 * f + 1;
        2 * f <= t;
        x <= 2 * m + 2 * h - 1 - t;
        m <= z
    }
    {y:int | ~m <= y; y <= m}
    .<4194304-h>.
(
    pt: MUL(t, h, z) | h: llint(h),
    x: llint(x),
    y: llint(y)
):<> [r:nat | r <= 2 * m + 8388608] llint(r) =
    if h > HYPOT_LAST_HALF_VALUE then
        x
    else let
        stadef n = t - f
        stadef g = ndiv(n, 2)

        prval [w:int] pgrow = grows{m,h,t,f,z}(pt)
        prval [v:int] pturn = turns{m,h,t,x}()
        prval pnext = halves{m,h,t,n,z}(pt)
        prval () = quotient_lt{x + h}{h + h}{m + 1,v}(pturn)
        prval () = quotient_le{x + h,h + h}()
        val p = h + h
        val turn = (x + h) / p
    in
        if y > 0LL then let
            prval () = quotient_lt{y + h}{h + h}{f + 2,w}(pgrow)
            prval () = quotient_le{y + h,h + h}()
        in
            rotate{m,g}(pnext | p, x + (y + h) / p, y - turn)
        end else let
            prval () = quotient_lt{h - 1 - y}{h + h}{f + 2,w}(pgrow)
            prval () = quotient_le{h - 1 - y,h + h}()
        in
            rotate{m,g}(pnext | p, x + (h - 1LL - y) / p, y + turn)
        end
    end

(* The vector turned into the sector around the x axis: x becomes the larger magnitude, |y| <= x. *)
typedef HypotSector(m:int) = [x,y:int | 0 <= x; x <= m; ~m <= y; y <= m] @(int(x), int(y))

fn sector_of{m:nat | m < HYPOT_SCALED_END}{x,y:int | ~m <= x; x <= m; ~m <= y; y <= m}(
    x: int(x),
    y: int(y)
):<> HypotSector(m) =
    if y > x then
        (if y > ~x then @(y, ~x) else @(~x, ~y))
    else if y < ~x then
        @(~y, x)
    else
        @(x, y)

fn component_abs{v:int | ~HYPOT_COMPONENT <= v; v <= HYPOT_COMPONENT}(
    v: int(v)
):<> [u:nat | u <= HYPOT_COMPONENT; (v > 0 && u == v) || (v <= 0 && u == ~v)] int(u) =
    if v > 0 then v else ~v

(* The rotated x taken back to a length: times the shrink factor (ft_trig_downscale), over the scale d
   of the vector, both rounded to the nearest. *)
fn length_of
    {m:nat}
    {d,x:nat |
        4096 <= d;
        d <= HYPOT_SCALED_END;
        m <= HYPOT_COMPONENT * d;
        m < HYPOT_SCALED_END;
        x <= 2 * m + 8388608
    }
(d: int(d), x: llint(x)):<> [r:nat | r <= 262144] int(r) = let
    prval () = quotient_mul_le{x * 3688454934 + 1073741824}{4294967296}()
    prval () = quotient_le{x * 3688454934 + 1073741824,4294967296}()
    val shrunk = (x * HYPOT_SHRINK + 1073741824LL) / 4294967296LL

    stadef total = ndiv(x * 3688454934 + 1073741824, 4294967296) + ndiv(d, 2)

    prval pbound = mul_make{262145,d}()
    prval () = mul_elim(pbound)
    prval () = quotient_lt{total}{d}{262145,262145 * d}(pbound)
    prval () = quotient_le{total,d}()
in
    int_of_llint((shrunk + g1int2int_int_llint(d / 2)) / g1int2int_int_llint(d))
end

(* The vector doubled until its larger component m reaches 2^29 (ft_trig_prenorm, whose shift is at
   least 12 for these components): d is 2^shift. *)
fun scaled
    {m,d:nat | 1 <= m; m < HYPOT_SCALED_END; 1 <= d; d <= m; m <= HYPOT_COMPONENT * d}
    {x,y:int | ~m <= x; x <= m; ~m <= y; y <= m}
    .<HYPOT_SCALED_END-m>.
(m: int(m), d: int(d), x: int(x), y: int(y)):<> [r:nat | r <= 262144] int(r) =
    if m < HYPOT_SCALED_MIN_VALUE then
        scaled(2 * m, 2 * d, 2 * x, 2 * y)
    else let
        val @(u, v) = sector_of{m}(x, y)
        prval pt = mul_make{m,1}()
        prval () = mul_elim(pt)
        val r = rotate{m,ndiv(m,2)}(pt | 1LL, g1int2int_int_llint(u), g1int2int_int_llint(v))
    in
        length_of{m}(d, r)
    end

implement ft_hypot(a, b) = let
    val u = component_abs(a)
    val v = component_abs(b)
in
    if u = 0 then
        v
    else if v = 0 then
        u
    else if u < v then
        scaled(v, 1, a, b)
    else
        scaled(u, 1, a, b)
end
