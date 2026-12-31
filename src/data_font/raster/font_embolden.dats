#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* Synthetic emboldening of a loaded outline as FreeType does it (freetype-2.14.3):
   FT_GlyphSlot_Embolden's strength (src/base/ftsynth.c, FT_GlyphSlot_AdjustWeight),
   FT_Outline_Get_Orientation and FT_Outline_EmboldenXY (src/base/ftoutln.c) over
   FT_Vector_NormLen (src/base/ftcalc.c), in exact integers on the 26.6 points. *)
staload "data_font/raster/font_fixed.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_metrics.sats"
staload "data_font/raster/private/font_embolden.sats"

(* An em over 24 of a size in 26.6 pixels: 65536 is 64 * 1024. *)
fn strength_at{n:nat | n <= 6144}(ink: int(n)):<> BoldStrength = let
    val w = 2730 * ink
    prval () = quotient_mul_le{2730 * n}{65536}()
in
    arith_ndiv(w, 65536)
end

implement bold_strength26(px) = strength_at(64 * px)

(* ---- integer helpers ---- *)

(* C's int32 view of a 64-bit value: its low 32 bits as a two's complement number (the wrap
   FT_Vector_NormLen relies on); 2^40 is a multiple of 2^32 that makes the dividend natural. *)
fn wrap32{v:int | ~1099511627776 <= v; v <= 1099511627776}(
    v: llint(v)
):<> [w:int | ~2147483648 <= w; w <= 2147483647] llint(w) = let
    val t = (v + 1099511627776LL) % 4294967296LL
in
    (if t >= 2147483648LL then t - 4294967296LL else t): [w:int |
        ~2147483648 <= w;
        w <= 2147483647
    ] llint(w)
end

(* n / 65536 rounded down (an arithmetic right shift by 16). *)
fn floor65536{N:nat | N <= 4611686018427387904}{n:int | ~N <= n; n <= N}(
    n: llint(n)
):<> [q:int | 65536 * q <= N; ~N - 65536 <= 65536 * q] llint(q) =
    if n >= 0LL then let
        prval () = quotient_mul_le{n}{65536}()
    in
        n / 65536LL
    end else let
        prval () = quotient_mul_le{~n + 65535}{65536}()
    in
        0LL - (0LL - n + 65535LL) / 65536LL
    end

(* n / 256 rounded down (an arithmetic right shift by 8). *)
fn floor256{N:nat | N <= 4611686018427387904}{n:int | ~N <= n; n <= N}(
    n: llint(n)
):<> [q:int | 256 * q <= N; ~N - 256 <= 256 * q] llint(q) =
    if n >= 0LL then let
        prval () = quotient_mul_le{n}{256}()
    in
        n / 256LL
    end else let
        prval () = quotient_mul_le{~n + 255}{256}()
    in
        0LL - (0LL - n + 255LL) / 256LL
    end

(* n / 65536 and n / 512 rounded toward zero (C's signed division). *)
fn trunc65536{N:nat | N <= 4611686018427387904}{n:int | ~N <= n; n <= N}(
    n: llint(n)
):<> [q:int | 65536 * q <= N; ~N <= 65536 * q] llint(q) =
    if n >= 0LL then let
        prval () = quotient_mul_le{n}{65536}()
    in
        n / 65536LL
    end else let
        prval () = quotient_mul_le{~n}{65536}()
    in
        0LL - (0LL - n) / 65536LL
    end

fn trunc512{N:nat | N <= 4611686018427387904}{n:int | ~N <= n; n <= N}(
    n: llint(n)
):<> [q:int | 512 * q <= N; ~N <= 512 * q] llint(q) =
    if n >= 0LL then let
        prval () = quotient_mul_le{n}{512}()
    in
        n / 512LL
    end else let
        prval () = quotient_mul_le{~n}{512}()
    in
        0LL - (0LL - n) / 512LL
    end

(* FT_MSB of v (1 <= v < 2^17) and 0xAAAAAAAA >> (31 - FT_MSB(v)) beside it: the powers of two
   from 2^16 down, the threshold halved with them. *)
typedef Msb = @{
    m = [m:nat | m <= 16] int(m),
    threshold = [t:nat | t <= 87381] int(t)
}

(* What FT_MSB is asked of: a length estimate (at most 3/2 of 2^16) or an outline extent. *)
typedef MsbArg = [v:pos | v <= 98304] int(v)

fun msb_scan{k:nat | k <= 16}{p,t:nat | p <= 65536; t <= 87381} .<k>. (
    v: MsbArg,
    k: int(k),
    p: int(p),
    t: int(t)
):<> Msb =
    if v >= p then
        @{m = k, threshold = t}
    else if k = 0 then
        @{m = 0, threshold = t}
    else let
        prval () = quotient_le{p,2}()
        prval () = quotient_le{t,2}()
    in
        msb_scan(v, k - 1, arith_ndiv(p, 2), arith_ndiv(t, 2))
    end

fn msb_of(v: MsbArg):<> Msb = msb_scan(v, 16, 65536, 87381)

(* 2^s for 0 <= s <= 16: 2^16 halved 16 - s times. *)
fun pow2_scan{k:nat}{p:pos | p <= 65536} .<k>. (
    k: int(k),
    p: llint(p)
):<> [q:pos | q <= 65536] llint(q) =
    if k = 0 then
        p
    else let
        prval () = quotient_le{p,2}()
        val h = p / 2LL
    in
        (* clamp: not reached, 2^16 is halved at most 16 times *)
        if h > 0LL then pow2_scan(k - 1, h) else 1LL
    end

fn pow2{s:nat | s <= 16}(s: int(s)):<> [q:pos | q <= 65536] llint(q) = pow2_scan(16 - s, 65536LL)

(* ---- FT_Vector_NormLen ---- *)

(* A difference of two outline coordinates. *)
typedef Diff26 = [v:int | ~65536 <= v; v <= 65536] int(v)

(* A unit vector component in 16.16 and a length in 26.6 as FT_Vector_NormLen leaves them. *)
stadef UNIT_MAX = 655360
typedef UnitPart = [v:int | ~UNIT_MAX <= v; v <= UNIT_MAX] llint(v)
stadef LEN_MAX = 196608
typedef VecLen = [l:nat | l <= LEN_MAX] llint(l)

typedef Normed = @{
    x = UnitPart,
    y = UnitPart,
    len = VecLen
}

(* A prenormalized component (between 2/3 and 4/3 of 2^16 for the length estimate). *)
typedef Prenorm = [v:nat | v <= 131072] llint(v)
typedef NewtonB = [b:int | ~262144 <= b; b <= 262144] llint(b)

fn estimate(x: Prenorm, y: Prenorm):<> [l:nat | l <= 196608] llint(l) = let
    prval () = quotient_le{131072,2}()
in
    if x > y then x + y / 2LL else y + x / 2LL
end

(* clamp: x << shift stays below 2^17, the shift is chosen from FT_MSB so that the length estimate
   lands between 2/3 and 4/3 of 2^16 and a component is at most the estimate. *)
fn prenorm_up{v:nat | v <= 65536}(v: int(v), f: [q:pos | q <= 65536] llint(q)):<> Prenorm = let
    val p = fx_mul{65536,65536}(g1int2int_int_llint(v), f)
in
    if p > 131072LL then
        131072LL
    else if p < 0LL then
        0LL
    else
        p
end

typedef UnitPair = @{
    u = UnitPart,
    v = UnitPart
}

(* u = x + (x * b >> 16), as FreeType's Newton step. *)
fn newton_part(x: Prenorm, b: NewtonB):<> UnitPart =
    x + floor65536{34359738368}(fx_mul{131072,262144}(x, b))

(* Newton's iterations on the reciprocal length minus one (b) until the correction z is not
   positive (at most 7 in 54472 emboldenings of the embedded faces at 8 .. 96 px): every further
   iteration raises b. *)
fun newton{b:int | ~262144 <= b; b <= 262144} .<262144-b>. (
    x: Prenorm,
    y: Prenorm,
    b: llint(b)
):<> UnitPair = let
    val u = newton_part(x, b)
    val v = newton_part(y, b)
    val s = fx_mul{UNIT_MAX,UNIT_MAX}(u, u) + fx_mul{UNIT_MAX,UNIT_MAX}(v, v)
    val z1 = trunc512{2147483648}(0LL - wrap32(s))
    val factor = floor256{327680}(65536LL + b)
    val z = trunc65536{5372903424}(fx_mul{4194304,1281}(z1, factor))
    val b2 = b + z
in
    if z <= 0LL then
        @{u = u, v = v}
    else if b2 > 262144LL then
    (* clamp: not reached, b stays near 0x10000 - |v| and its corrections shrink *)
    @{u = u, v = v} else
        newton(x, y, b2)
end

(* The length back from the unit vector: 0x10000 + (int32)(u x + v y) / 0x10000, then the shift
   undone (rounded when it was a shift up). *)
fn length_of(n: UnitPair, x: Prenorm, y: Prenorm):<> [l:int | 32768 <= l; l <= 98304] llint(l) = let
    val w = fx_mul{UNIT_MAX,131072}(n.u, x) + fx_mul{UNIT_MAX,131072}(n.v, y)
in
    65536LL + trunc65536{2147483648}(wrap32(w))
end

(* (l + f / 2) / f: the length scaled back down by a shift f = 2^s, rounded. *)
fn rounded_down{l:nat | l <= 98304}{d:pos | d <= 65536}(l: llint(l), d: llint(d)):<> VecLen = let
    prval () = quotient_le{d,2}()
    val n = l + d / 2LL
    prval () = quotient_le{l + ndiv(d,2),d}()
in
    n / d
end

fn signed_unit(side: Diff26, u: UnitPart):<> UnitPart = if side < 0 then 0LL - u else u

(* FT_Vector_NormLen of a nonzero (x, y) with both components nonzero, as magnitudes. *)
fn normlen_both{x,y:pos | x <= 65536; y <= 65536}(
    x: int(x),
    y: int(y)
):<> @{pair = UnitPair, len = VecLen} = let
    val l0 = (if x > y then x + y / 2 else y + x / 2): [l:pos | l <= 98304] int(l)
    val msb = msb_of(l0)
    val shift = 16 - msb.m - ((if l0 >= msb.threshold then 1 else 0): [c:nat | c <= 1] int(c))
in
    if shift > 0 then let
        val f = pow2(shift)
        val xs = prenorm_up(x, f)
        val ys = prenorm_up(y, f)
        val l1 = estimate(xs, ys)
        val n = newton(xs, ys, 65536LL - l1)
    in
        @{pair = n, len = rounded_down(length_of(n, xs, ys), f)}
    end else if shift = 0 then let
        val xs = g1int2int_int_llint(x)
        val ys = g1int2int_int_llint(y)
        val l1 = g1int2int_int_llint(l0)
        val n = newton(xs, ys, 65536LL - l1)
    in
        @{pair = n, len = length_of(n, xs, ys)}
    end else let
        val xs = g1int2int_int_llint(x / 2)
        val ys = g1int2int_int_llint(y / 2)
        val l1 = g1int2int_int_llint(l0 / 2)
        val n = newton(xs, ys, 65536LL - l1)
    in
        @{pair = n, len = 2LL * length_of(n, xs, ys)}
    end
end

fn magnitude26(v: Diff26):<> [m:nat | m <= 65536] int(m) = if v < 0 then ~v else v

fn normlen(x: Diff26, y: Diff26):<> Normed = let
    val ax = magnitude26(x)
    val ay = magnitude26(y)
in
    if ax = 0 then @{
        x = 0LL,
        y = (
            if ay > 0 then (
                if y < 0 then
                    g1int2int_int_llint(~65536)
                else
                    65536LL
            ) else
                0LL
        ): UnitPart,
        len = g1int2int_int_llint(ay)
    } else if ay = 0 then @{
        x = (
            if x < 0 then
                g1int2int_int_llint(~65536)
            else
                65536LL
        ): UnitPart,
        y = 0LL,
        len = g1int2int_int_llint(ax)
    } else let
        val r = normlen_both(ax, ay)
    in
        @{x = signed_unit(x, r.pair.u), y = signed_unit(y, r.pair.v), len = r.len}
    end
end

(* ---- FT_Outline_Get_Orientation ---- *)

datatype Orientation =
      OrientTrueType
    | OrientPostScript
    | OrientNone

typedef Box26 = @{
    xmin = Outline26,
    xmax = Outline26,
    ymin = Outline26,
    ymax = Outline26
}

fn px26{i:nat | i < POINT_CAP}(f: !Font, i: int(i)):<> Outline26 = outline26_of(pt_x(f, i))

fn py26{i:nat | i < POINT_CAP}(f: !Font, i: int(i)):<> Outline26 = outline26_of(pt_y(f, i))

fn min26(a: Outline26, b: Outline26):<> Outline26 = if a < b then a else b

fn max26(a: Outline26, b: Outline26):<> Outline26 = if a > b then a else b

fun cbox_from{i,n:nat | i <= n; n <= POINT_LIMIT} .<n-i>. (
    f: !Font,
    i: int(i),
    n: int(n),
    b: Box26
):<> Box26 =
    if i >= n then
        b
    else let
        val x = px26(f, i)
        val y = py26(f, i)
    in
        cbox_from(
            f,
            i + 1,
            n,
            @{
                xmin = min26(b.xmin, x),
                xmax = max26(b.xmax, x),
                ymin = min26(b.ymin, y),
                ymax = max26(b.ymax, y)
            }
        )
    end

(* FT_MSB(v) - 14, at least 0. *)
fn shift_of{v:pos | v <= 65536}(v: int(v)):<> [s:nat | s <= 2] int(s) = let
    val r = msb_of(v)
    val m = r.m
in
    if m > 14 then m - 14 else 0
end

(* v >> s for s <= 2. *)
fn shifted(v: Outline26, s: [s:nat | s <= 2] int(s)):<> Outline26 =
    if s = 0 then
        v
    else if s = 1 then
        ft_floor_div(v, 2)
    else
        ft_floor_div(v, 4)

stadef AREA_TERM = 4294967296

(* The area terms of points i .. last (the previous one p), added to an area of the points
   before i. *)
fun area_walk
    {i,last:nat | i <= last + 1; last < POINT_LIMIT}
    {a:int | ~AREA_TERM * i <= a; a <= AREA_TERM * i}
    .<last+1-i>.
(
    f: !Font,
    i: int(i),
    last: int(last),
    sx: [s:nat | s <= 2] int(s),
    sy: [s:nat | s <= 2] int(s),
    px: Outline26,
    py: Outline26,
    area: llint(a)
):<> [b:int | ~AREA_TERM * (last + 1) <= b; b <= AREA_TERM * (last + 1)] llint(b) =
    if i > last then
        area
    else let
        val cx = shifted(px26(f, i), sx)
        val cy = shifted(py26(f, i), sy)
        val term = fx_mul{65536,65536}(g1int2int_int_llint(cy - py), g1int2int_int_llint(cx + px))
    in
        area_walk(f, i + 1, last, sx, sy, cx, cy, area + term)
    end

(* The orientation of the outline from the area of the contours from c on, the first starting at
   point first (every point before it counted in the area): positive is PostScript's, negative
   TrueType's; an end that does not close a contour inside the points leaves no orientation. *)
fun area_orientation
    {c,nc,first,np:nat | c <= nc; nc <= CONTOUR_CAP; first <= np; np <= POINT_LIMIT}
    {a:int | ~AREA_TERM * first <= a; a <= AREA_TERM * first}
    .<nc-c>.
(
    f: !Font,
    c: int(c),
    nc: int(nc),
    first: int(first),
    np: int(np),
    sx: [s:nat | s <= 2] int(s),
    sy: [s:nat | s <= 2] int(s),
    area: llint(a)
):<> Orientation =
    if c >= nc then (
        if area > 0LL then
            OrientPostScript()
        else if area < 0LL then
            OrientTrueType()
        else
            OrientNone()
    ) else let
        val last = end_get(f, c)
    in
        if last < first then
            OrientNone()
        else if last >= np then
            OrientNone()
        else let
            val px = shifted(px26(f, last), sx)
            val py = shifted(py26(f, last), sy)
            val sum = area_walk(f, first, last, sx, sy, px, py, area)
        in
            area_orientation(f, c + 1, nc, last + 1, np, sx, sy, sum)
        end
    end

fn orientation_in{np:pos | np <= POINT_LIMIT}(
    f: !Font,
    np: int(np),
    nc: ContourCount
):<> Orientation = let
    val x0 = px26(f, 0)
    val y0 = py26(f, 0)
    val b = cbox_from(f, 1, np, @{xmin = x0, xmax = x0, ymin = y0, ymax = y0})
    val xmin = b.xmin
    val xmax = b.xmax
    val ymin = b.ymin
    val ymax = b.ymax
in
    if xmin >= xmax then
        OrientNone()
    else if ymin >= ymax then
        OrientNone()
    else let
        (* FT_MSB(|xmax| | |xmin|) is FT_MSB of the larger magnitude *)
        val ax = max26(max26(xmax, ~xmax), max26(xmin, ~xmin))
        val sx = (if ax > 0 then shift_of(ax) else 0): [s:nat | s <= 2] int(s)
        val sy = shift_of(ymax - ymin)
    in
        area_orientation(f, 0, nc, 0, np, sx, sy, 0LL)
    end
end

(* ---- FT_Outline_EmboldenXY ---- *)

(* Half the strength in 26.6 (FT_Outline_EmboldenXY's xstrength / 2). *)
typedef Half = [s:nat | s <= 128] int(s)

stadef SHIFT_MAX = 257711144960
typedef Shift = [v:int | ~SHIFT_MAX <= v; v <= SHIFT_MAX] llint(v)

typedef Moves = @{
    x = Shift,
    y = Shift
}

(* A move of a point: half the strength plus its shift. *)
typedef Move = [v:int | ~SHIFT_MAX - 128 <= v; v <= SHIFT_MAX + 128] llint(v)

fn half_of{s:nat | s <= 255}(s: int(s)):<> Half = let
    prval () = quotient_mul_le{s}{2}()
in
    arith_ndiv(s, 2)
end

(* An edge of nonzero length: its unit vector and length. *)
typedef Edge = @{
    x = UnitPart,
    y = UnitPart,
    len = [l:pos | l <= LEN_MAX] llint(l)
}

fn min_len(a: VecLen, b: VecLen):<> VecLen = if a < b then a else b

(* A component of the shift: the bisector component scaled to the strength, or to the shorter edge
   when the turn is so sharp that the strength would overshoot it. *)
fn shift_part(
    side: [v:int | ~1310720 <= v; v <= 1310720] llint(v),
    strength: Half,
    l: VecLen,
    d: [v:int | 4096 <= v; v <= 13172736] llint(v),
    q: [v:int | ~13107200 <= v; v <= 13107200] llint(v)
):<> Shift = let
    val s = g1int2int_int_llint(strength)
in
    if ft_mulfix{128,13107200,25600}(s, q) <= ft_mulfix{LEN_MAX,13172736,39518208}(l, d) then
        ft_muldiv{1310720,128,13172736,2147483647}(side, s, d)
    else
        ft_muldiv{1310720,LEN_MAX,13107200,SHIFT_MAX}(side, l, q)
end

fn turn_moves(o: Orientation, inn: Edge, out: Edge, xs: Half, ys: Half):<> Moves = let
    val d =
        ft_mulfix{UNIT_MAX,UNIT_MAX,6553600}(inn.x, out.x)
            + ft_mulfix{UNIT_MAX,UNIT_MAX,6553600}(inn.y, out.y)
in
    (* shift only if the turn is less than about 160 degrees *)
    if d > g1int2int_int_llint(~61440) then let
        val d1 = d + 65536LL
        val bx = inn.y + out.y
        val by = inn.x + out.x
        val q =
            ft_mulfix{UNIT_MAX,UNIT_MAX,6553600}(out.x, inn.y)
                - ft_mulfix{UNIT_MAX,UNIT_MAX,6553600}(out.y, inn.x)
        val l = min_len(inn.len, out.len)
    in
        case+ o of
        | OrientTrueType() => @{
                x = shift_part(0LL - bx, xs, l, d1, 0LL - q),
                y = shift_part(by, ys, l, d1, 0LL - q)
            }
        | OrientPostScript() => @{
                x = shift_part(bx, xs, l, d1, q),
                y = shift_part(0LL - by, ys, l, d1, q)
            }
        | OrientNone() => @{x = 0LL, y = 0LL}
    end else
        @{x = 0LL, y = 0LL}
end

(* The point at position p of a contour of n points from first: position 0 is the last point, 1
   the first, n + 1 the first again (FreeType's j = j < last ? j + 1 : first, unwound). *)
fn point_at{first,n,p:nat | 1 <= n; first + n <= POINT_LIMIT; p <= 3 * n}(
    first: int(first),
    n: int(n),
    p: int(p)
):<> [v:nat | first <= v; v < first + n] int(v) = first + arith_nmod(p + n - 1, n)

(* The unit vector and length of the edge from position p to position q. *)
fn normed_at{first,n,p,q:nat | 1 <= n; first + n <= POINT_LIMIT; p <= 3 * n; q <= 3 * n}(
    f: !Font,
    first: int(first),
    n: int(n),
    p: int(p),
    q: int(q)
):<> Normed = let
    val i = point_at(first, n, p)
    val j = point_at(first, n, q)
in
    normlen(px26(f, j) - px26(f, i), py26(f, j) - py26(f, i))
end

(* The points at positions p .. q - 1 moved by (dx, dy). *)
fun move_run{first,n,p,q:nat | 1 <= n; first + n <= POINT_LIMIT; p <= q; q <= 3 * n} .<q-p>. (
    f: !Font,
    first: int(first),
    n: int(n),
    p: int(p),
    q: int(q),
    dx: Move,
    dy: Move
):<!wrt> void =
    if p >= q then
        ()
    else let
        val i = point_at(first, n, p)
        val x = g1int2int_int_llint(px26(f, i)) + dx
        val y = g1int2int_int_llint(py26(f, i)) + dy
        val () = pt_set(f, i, outline26_wide(x), outline26_wide(y), pt_on(f, i))
    in
        move_run(f, first, n, p + 1, q, dx, dy)
    end

(* The turn from the edge inn to the edge out at position i: the points from i up to j (where out
   ends) moved by half the strength plus the turn's shift. *)
fn move_turn{first,n,i,j:nat | 1 <= n; first + n <= POINT_LIMIT; i <= j; j <= 3 * n}(
    f: !Font,
    o: Orientation,
    xs: Half,
    ys: Half,
    first: int(first),
    n: int(n),
    i: int(i),
    j: int(j),
    inn: Edge,
    out: Edge
):<!wrt> void = let
    val m = turn_moves(o, inn, out, xs, ys)
in
    move_run(f, first, n, i, j, g1int2int_int_llint(xs) + m.x, g1int2int_int_llint(ys) + m.y)
end

(* FT_Outline_EmboldenXY's loop over a contour, in three stretches by what it has seen. j walks the
   positions one by one; i is the start of the edge into j and moves to j when the points up to
   j are moved; the loop ends when j comes round to i or i to the anchor k (the first turn).
   First stretch: no incoming edge yet, i is the last point (position 0); the first edge of
   nonzero length becomes the incoming one. *)
fun walk_start{first,n,j:nat | 1 <= n; first + n <= POINT_LIMIT; 1 <= j; j <= n} .<2,n-j>. (
    f: !Font,
    o: Orientation,
    xs: Half,
    ys: Half,
    first: int(first),
    n: int(n),
    j: int(j)
):<!wrt> void =
    if j >= n then
        ()
    else let
        val out = normed_at(f, first, n, 0, j)
        val l = out.len
    in
        if l = 0LL then
            walk_start(f, o, xs, ys, first, n, j + 1)
        else
            walk_open(f, o, xs, ys, first, n, j, j + 1, @{x = out.x, y = out.y, len = l})
    end

(* Second stretch: an incoming edge inn ending at position i (i < n), no turn made yet. The first
   turn makes i the anchor k and its incoming edge the anchor's edge. *)
and walk_open
    {first,n,i,j:nat | 1 <= n; first + n <= POINT_LIMIT; i < n; i < j; j <= i + n}
    .<1,i+n-j>.
(
    f: !Font,
    o: Orientation,
    xs: Half,
    ys: Half,
    first: int(first),
    n: int(n),
    i: int(i),
    j: int(j),
    inn: Edge
):<!wrt> void =
    if j - i >= n then
        ()
    else let
        val out = normed_at(f, first, n, i, j)
        val l = out.len
    in
        if l = 0LL then
            walk_open(f, o, xs, ys, first, n, i, j + 1, inn)
        else let
            val e: Edge = @{x = out.x, y = out.y, len = l}
            val () = move_turn(f, o, xs, ys, first, n, i, j, inn, e)
        in
            walk_anchored(f, o, xs, ys, first, n, i, j, j + 1, e, inn)
        end
    end

(* Third stretch: the anchor at position k with its edge anchor; i is past k and at most a round
   after it, j at most a round after k: when j reaches the anchor again its edge is the anchor's,
   the last turn moves the points up to it and i is the anchor. *)
and walk_anchored
    {first,n,k,i,j:nat |
        1 <= n;
        first + n <= POINT_LIMIT;
        k < n;
        k < i;
        i <= k + n;
        i < j;
        j <= k + n
    }
    .<0,k+n-j>.
(
    f: !Font,
    o: Orientation,
    xs: Half,
    ys: Half,
    first: int(first),
    n: int(n),
    k: int(k),
    i: int(i),
    j: int(j),
    inn: Edge,
    anchor: Edge
):<!wrt> void =
    if j - i >= n then
        ()
    else if j >= k + n then
        move_turn(f, o, xs, ys, first, n, i, j, inn, anchor)
    else let
        val out = normed_at(f, first, n, i, j)
        val l = out.len
    in
        if l = 0LL then
            walk_anchored(f, o, xs, ys, first, n, k, i, j + 1, inn, anchor)
        else let
            val e: Edge = @{x = out.x, y = out.y, len = l}
            val () = move_turn(f, o, xs, ys, first, n, i, j, inn, e)
        in
            walk_anchored(f, o, xs, ys, first, n, k, j, j + 1, e, anchor)
        end
    end

fun embolden_contours
    {c,nc,first,np:nat | c <= nc; nc <= CONTOUR_CAP; first <= np; np <= POINT_LIMIT}
    .<nc-c>.
(
    f: !Font,
    o: Orientation,
    xs: Half,
    ys: Half,
    c: int(c),
    nc: int(nc),
    first: int(first),
    np: int(np)
):<!wrt> void =
    if c >= nc then
        ()
    else let
        val last = end_get(f, c)
    in
        if last < first then
            ()
        else if last >= np then
            ()
        else let
            val () = walk_start(f, o, xs, ys, first, last - first + 1, 1)
        in
            embolden_contours(f, o, xs, ys, c + 1, nc, last + 1, np)
        end
    end

fn embolden_points(f: !Font, half: Half):<!wrt> void = let
    val np = font_get_point_count(f)
    val nc = font_get_contour_count(f)
in
    if np <= 0 then
        ()
    else if half = 0 then
        ()
    else
        case+ orientation_in(f, np, nc) of
        | OrientNone() => ()
        | OrientTrueType() => embolden_contours(f, OrientTrueType(), half, half, 0, nc, 0, np)
        | OrientPostScript() => embolden_contours(f, OrientPostScript(), half, half, 0, nc, 0, np)
end

implement outline_embolden(f, advance) = let
    val strength = strength_at(font_ink_size(f))
    val () = embolden_points(f, half_of(strength))
in
    if advance > 0 then
        advance + strength
    else
        advance
end
