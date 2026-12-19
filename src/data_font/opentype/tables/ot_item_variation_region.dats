#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "foundation/arith.sats"
#include "foundation/quotient.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "data_font/opentype/tables/ot_item_variation.sats"

typedef S16 = [i:int | ~32768 <= i; i <= 32767] int(i)

(* A region outside its list or outside the image is logged and contributes 0, never read. *)
fn region_missing():<1> [s:nat | s <= 65536] int(s) = let
    val () = println!("event=item_var_region status=rejected reason=region_outside_list")
in
    0
end

(* The scalars below are quotients of 64-bit products of 16-bit quantities (a row of the axis over
   its tent, the product of two weights), proven 0..65536: the quotient of x * 65536 by d > x is
   below 65537 (quotient_lt) and natural (quotient_le), so it narrows to an int with no test. *)
fn fixed16_ratio{x,d:int | 0 <= x; x < d; d <= 65535}(
    x: int(x),
    d: int(d)
):<> [s:nat | s <= 65536] int(s) = let
    prval () = quotient_le{x * 65536,d}()
    prval () = quotient_lt{x * 65536}{d}{65537,65537 * d}(mul_make{65537,d}())
    val wide = llint_mul(g1int2int_int_llint(x), g1int2int_int_llint(65536))
in
    int_of_llint(llint_ndiv(wide, g1int2int_int_llint(d)))
end

(* The axis scalar of a coordinate: start <= c < peak rises, peak < c <= finish falls. *)
fn tent_rising{s,p,x:int | ~32768 <= s; s <= x; x < p; p <= 32767}(
    start: int(s),
    peak: int(p),
    c: int(x)
):<> [r:nat | r <= 65536] int(r) = fixed16_ratio(c - start, peak - start)

fn tent_falling{p,f,x:int | ~32768 <= p; p < x; x <= f; f <= 32767}(
    peak: int(p),
    finish: int(f),
    c: int(x)
):<> [r:nat | r <= 65536] int(r) = fixed16_ratio(finish - c, finish - peak)

fn axis_scalar(start: S16, peak: S16, finish: S16, c: S16):<> [s:nat | s <= 65536] int(s) =
    if start > peak then
        0
    else if peak > finish then
        0
    else if peak = 0 then
        WORD16_MODULUS
    else if c < start then
        0
    else if c > finish then
        0
    else if c = peak then
        WORD16_MODULUS
    else if c < peak then
        tent_rising(start, peak, c)
    else
        tent_falling(peak, finish, c)

(* The coordinate of an axis: at offset 8 when the buffer is exactly a header plus one word per
   axis, else at offset 0; a coordinate outside the buffer is 0. Both reads are proven. The count is
   the caller's, of any sign and size: none above it is never an axis (axis < count), and a count
   past 1000000000 is not the header-plus-words length of any buffer (a buffer is at most SZ_MAX). *)
fn axis_coord{k,a:nat | a <= 65535}{c:int}(coords: !BufN(k), axis: int(a), count: int(c)):<1> S16 =
    if axis < count then let
        val len = bufn_len(coords)
        val at0 = 2 * axis
        val at8 = 8 + 2 * axis
    in
        if at8 + 2 <= len then (
            if count <= 1000000000 && len = 8 + 2 * count then
                sfnt_s16_at(coords, at8)
            else if at0 + 2 <= len then
                sfnt_s16_at(coords, at0)
            else
                0
        ) else if at0 + 2 <= len then
            sfnt_s16_at(coords, at0)
        else
            0
    end else
        0

(* The product of two 16.16 weights, rescaled: acc * sc / 65536 of weights in 0..65536, at most
   65536 by the product's bound (the quotient of at most 65536 * 65536 by 65536). *)
fn weigh{a,w:nat | a <= 65536; w <= 65536}(
    acc: int(a),
    sc: int(w)
):<> [s:nat | s <= 65536] int(s) = let
    prval pf = mul_make{a,w}()
    prval () = arith_mul_nat_bound{65536,65536}(pf)
    prval () = quotient_le{a * w,65536}()
    prval () = quotient_lt{a * w}{65536}{65537,65537 * 65536}(mul_make{65537,65536}())
    val wide = llint_mul(g1int2int_int_llint(acc), g1int2int_int_llint(sc))
in
    int_of_llint(llint_ndiv(wide, g1int2int_int_llint(65536)))
end

(* The axes of the region lie inside the span (at + 6*axes <= length): each coordinate is a proven read. *)
fun region_scalar_axes
    {n,o,l,at,a,i,k:nat | o + l <= n; o + l <= SZ_MAX; at + 6 * a <= l; i <= a; a <= 65535}
    {c:int}
    .<a-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    coords: !BufN(k),
    axisCount: int(c),
    at: int(at),
    axes: int(a),
    acc: [x:nat | x <= 65536] int(x),
    i: int(i)
):<1> [r:nat | r <= 65536] int(r) =
    if i >= axes then
        acc
    else if acc = 0 then
        0
    else let
        val start = ot_s16_at(b, s, at + 6 * i)
        val peak = ot_s16_at(b, s, at + 6 * i + 2)
        val finish = ot_s16_at(b, s, at + 6 * i + 4)
        val c = axis_coord(coords, i, axisCount)
        val sc = axis_scalar(start, peak, finish, c)
    in
        region_scalar_axes(b, s, coords, axisCount, at, axes, weigh(acc, sc), i + 1)
    end

(* The first byte of a region of the list, in 64-bit arithmetic: the product of the region
   index and the axis stride is a 32-bit value of two 16-bit counts, which a font may overflow. *)
stadef REGION_SPAN = 2147483648 * 393210 + 4

fn region_at{a:nat | a <= 65535}(
    regionIndex: int,
    axes: int(a)
):<> [r:int | ~REGION_SPAN <= r; r <= REGION_SPAN] llint(r) = let
    val [i:int] index = llint_of_any_int(regionIndex)
    prval pf = mul_make{i,6 * a}()
    prval () = arith_mul_bound_lemma{2147483648,393210}(pf)
in
    llint_add(g1int2int_int_llint(4), llint_mul(index, g1int2int_int_llint(6 * axes)))
end

fn region_inside{n,o,l,a,k:nat | o + l <= n; o + l <= SZ_MAX; a <= 65535}{c:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    coords: !BufN(k),
    axisCount: int(c),
    axes: int(a),
    atL: [t:int | ~REGION_SPAN <= t; t <= REGION_SPAN] llint(t)
):<1> [r:nat | r <= 65536] int(r) =
    if llint_add(atL, g1int2int_int_llint(6 * axes)) > g1int2int_int_llint(s.length) then
        region_missing()
    else let
        val at = airlock_int(airlock_i32(atL))
    in
        if at < 0 then
            region_missing()
        else if at > s.length then
            region_missing()
        else if at + 6 * axes > s.length then
            region_missing()
        else
            region_scalar_axes(b, s, coords, axisCount, at, axes, WORD16_MODULUS, 0)
    end

fn region_scalar_in{n,k:nat}(
    b: !BufN(n),
    regions: OtVariationRegionList,
    regionIndex: int,
    coords: !BufN(k),
    axisCount: int
):<1> [r:nat | r <= 65536] int(r) = let
    val s = ot_span_lift(regions.span)
    val m = bufn_len(b)
    val axes = regions.axisCount
    val count = airlock_int(axisCount)
in
    if not(ot_span_in(m, s)) then
        region_missing()
    else
        region_inside(b, s, coords, count, axes, region_at(regionIndex, axes))
end

implement ot_item_var_region_scalar_n{n,k}(b, regions, regionIndex, coords, axisCount) =
    if regionIndex < 0 then
        0
    else if regionIndex >= regions.regionCount then
        0
    else
        region_scalar_in(b, regions, regionIndex, coords, axisCount)
