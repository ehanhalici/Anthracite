(* The blur of cpu_blur.sats. The nine rows are added up first, three at a time; the sum of nine columns
   is then that of three neighbouring threes. So a pixel takes 15 additions of a pair, not 80. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload _ = "gfx_cpu/cpu_ink.dats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_rows.sats"
staload _ = "gfx_cpu/cpu_rows.dats"
staload "gfx_cpu/cpu_blur.sats"

(* The pixels taken lie this many radii on both sides of the middle one. *)
#define TAPS 4

(* ---- The copy ---- *)

implement copy_make() =
    COPY(
        mul_make{1,1}() | 0,
        0,
        1,
        1,
        1,
        mem_array_make_elt<Pixel>(i2sz(1), PIXEL_SEAL),
        ROW_SUMS,
        mem_array_make_elt<uint>(i2sz(ROW_SUMS), 0u),
        mem_array_make_elt<uint>(i2sz(ROW_SUMS), 0u)
    )

implement copy_free(copy) = let
    val+ ~COPY(_ | _, _, _, _, c, pixels, m, column, sums) = copy
    val () = mem_array_free<Pixel>(pixels, i2sz(c))
    val () = mem_array_free<uint>(column, i2sz(m))
in
    mem_array_free<uint>(sums, i2sz(m))
end

fn reach_first{v:nat | v <= PX_MAX}{r:pos | r <= PX_MAX}(
    v: int(v),
    radius: int(r)
):<> [a:nat | a <= v] int(a) = max(0, v - TAPS * radius)

fn reach_last{v:nat | v <= PX_MAX}{r:pos | r <= PX_MAX}{w:pos | w <= PX_MAX}(
    v: int(v),
    radius: int(r),
    w: int(w)
):<> [a:nat | a <= w] int(a) = min(w, v + TAPS * radius)

implement blur_reach(box, radius, w, h) = let
    val x1 = reach_last(box.x1, radius, w)
    val y1 = reach_last(box.y1, radius, h)
in
    @{
        x0 = min(reach_first(box.x0, radius), x1),
        y0 = min(reach_first(box.y0, radius), y1),
        x1 = x1,
        y1 = y1
    }
end

(* A box inside another has no more pixels. *)
extern prfun box_fits{w,h,a,b:nat | a <= w; b <= h}{n,k:int}(
    whole: MUL(h, w, n),
    part: MUL(b, a, k)
): [0 <= k; k <= n] void

primplement box_fits{w,h,a,b}{n,k}(whole, part) = let
    prval beside = mul_make{b,w - a}()
    prval below = mul_make{h - b,w}()
    prval () = mul_nat_nat_nat(part)
    prval () = mul_nat_nat_nat(beside)
    prval () = mul_nat_nat_nat(below)
in
    mul_isfun(mul_distribute2(mul_distribute(part, beside), below), whole)
end

fun rows_taken
    {m:addr}
    {c:nat | c <= PIXELS_MAX}
    {w,h,n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {x,a,y,b,k,e:nat | x + a <= w; y + b <= h; k <= e; e <= PIXELS_MAX}
    {i:nat | i <= b}
    .<b-i>.
(
    pf: MUL(h, w, n), into: MUL(b, a, k) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    y: int(y),
    pixels: !arrayptr(Pixel, m, e),
    a: int(a),
    b: int(b),
    i: int(i)
):<!wrt> void =
    if i < b then let
        val () = run_copy(frame, row_start(pf | y + i, w) + x, pixels, row_start(into | i, a), a)
    in
        rows_taken(pf, into | frame, w, x, y, pixels, a, b, i + 1)
    end else
        ()

(* Room for m numbers or pixels where there is less; what was there is given up. *)
fn{a:t@ype} room_for{l:addr}{n,m:nat | n <= SUMS_MAX; m <= SUMS_MAX}(
    held: arrayptr(a, l, n),
    n: int(n),
    m: int(m),
    x: a
):<1> [l2:addr] arrayptr(a, l2, max(n, m)) =
    if m <= n then
        held
    else let
        val () = mem_array_free<a>(held, i2sz(n))
    in
        mem_array_make_elt<a>(i2sz(m), x)
    end

fn box_taken
    {c:nat | c <= PIXELS_MAX}
    {w,h,n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {x,y:nat; a,b:pos | x + a <= w; y + b <= h}
(
    pf: MUL(h, w, n) | copy: &Copy >> _,
    frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    y: int(y),
    a: int(a),
    b: int(b)
):<1> void = let
    prval into = mul_make{b,a}()
    prval () = box_fits(pf, into)
    prval () = mul_elim(into)
    val n = arith_mul{b,a}(b, a)
    val+ ~COPY(_ | _, _, _, _, c, pixels, m, column, sums) = copy
    val pixels = room_for<Pixel>(pixels, c, n, PIXEL_SEAL)
    val column = room_for<uint>(column, m, ROW_SUMS * a, 0u)
    val sums = room_for<uint>(sums, m, ROW_SUMS * a, 0u)
    val () = rows_taken(pf, into | frame, w, x, y, pixels, a, b, 0)
in
    copy := COPY(into | x, y, a, b, max(c, n), pixels, max(m, ROW_SUMS * a), column, sums)
end

implement copy_take(pf | copy, frame, w, h, box) = let
    val x0 = box.x0
    val y0 = box.y0
    val x1 = min(box.x1, w)
    val y1 = min(box.y1, h)
in
    if x0 < x1 then
        if y0 < y1 then
            box_taken(pf | copy, frame, w, x0, y0, x1 - x0, y1 - y0)
        else
            ()
    else
        ()
end

(* ---- The sums of one row ---- *)

(* Two channels of a pixel to a number, sixteen bits apart: 81 levels of 255 stay below 2^16. The
   first half of a row of sums is for blue and red, the second for green and alpha. *)
macdef PAIR = 0xFF00FFu
macdef TAKEN = 81u
macdef TAKEN_LEVELS = 20655u

(* The pixels of three rows, n from each start on, to the sums from t on and to those from u on. *)
fn rows_added
    {l1,l2:addr}
    {m,c:nat | m <= SUMS_MAX; c <= PIXELS_MAX}
    {t,u,n:nat | t + n <= u; u + n <= m}
    {one,two,three:nat | one + n <= c; two + n <= c; three + n <= c}
(
    sums: !arrayptr(uint, l1, m),
    t: int(t),
    u: int(u),
    n: int(n),
    pixels: !arrayptr(Pixel, l2, c),
    one: int(one),
    two: int(two),
    three: int(three)
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        sums: !arrayptr(uint, l1, m),
        t: int(t),
        u: int(u),
        n: int(n),
        pixels: !arrayptr(Pixel, l2, c),
        one: int(one),
        two: int(two),
        three: int(three),
        i: int(i)
    ):<!wrt> void =
        if i < n then let
            val p = arrayptr_get_at(pixels, one + i)
            val q = arrayptr_get_at(pixels, two + i)
            val r = arrayptr_get_at(pixels, three + i)
            val low = arrayptr_get_at(sums, t + i)
            val high = arrayptr_get_at(sums, u + i)
            val low = low + (p land PAIR) + (q land PAIR) + (r land PAIR)
            val high = high + ((p >> 8) land PAIR) + ((q >> 8) land PAIR) + ((r >> 8) land PAIR)
            val () = arrayptr_set_at(sums, t + i, low)
            val () = arrayptr_set_at(sums, u + i, high)
        in
            each(sums, t, u, n, pixels, one, two, three, i + 1)
        end else
            ()
in
    each(sums, t, u, n, pixels, one, two, three, 0)
end

(* The same number in the n places from t on. *)
fn sums_filled{l:addr}{m:nat | m <= SUMS_MAX}{t,n:nat | t + n <= m}(
    sums: !arrayptr(uint, l, m),
    t: int(t),
    n: int(n),
    v: uint
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        sums: !arrayptr(uint, l, m),
        t: int(t),
        n: int(n),
        i: int(i),
        v: uint
    ):<!wrt> void =
        if i < n then let
            val () = arrayptr_set_at(sums, t + i, v)
        in
            each(sums, t, n, i + 1, v)
        end else
            ()
in
    each(sums, t, n, 0, v)
end

(* Each of the n places from t on becomes the sum of three of the others: the one as far from s, and
   the two that follow it apart from each other. *)
fn threes_added
    {l1,l2:addr}
    {m:nat | m <= SUMS_MAX}
    {t,s,n,apart:nat | t + n <= m; s + n + 2 * apart <= m}
(
    into: !arrayptr(uint, l1, m),
    t: int(t),
    n: int(n),
    sums: !arrayptr(uint, l2, m),
    s: int(s),
    apart: int(apart)
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        into: !arrayptr(uint, l1, m),
        t: int(t),
        n: int(n),
        sums: !arrayptr(uint, l2, m),
        s: int(s),
        apart: int(apart),
        i: int(i)
    ):<!wrt> void =
        if i < n then let
            val p = arrayptr_get_at(sums, s + i)
            val q = arrayptr_get_at(sums, s + apart + i)
            val r = arrayptr_get_at(sums, s + apart + apart + i)
            val () = arrayptr_set_at(into, t + i, p + q + r)
        in
            each(into, t, n, sums, s, apart, i + 1)
        end else
            ()
in
    each(into, t, n, sums, s, apart, 0)
end

(* v, or the nearer end of 0 .. top. *)
fn held{top:nat}{v:int}(
    v: int(v),
    top: int(top)
):<> [r:nat | r <= top; r == v || (r == 0 && v <= 0) || (r == top && v >= top)] int(r) =
    if v <= 0 then 0 else if v >= top then top else v

(* Where the row y of the copy begins; the first or the last one for a row outside. *)
fn held_row{w,h:pos; k:nat | w <= PX_MAX; h <= PX_MAX; k <= PIXELS_MAX}{y:int}(
    pf: MUL(h, w, k) | y: int(y),
    w: int(w),
    h: int(h)
):<> [b:nat | b + w <= k] int(b) = row_start(pf | held(y, h - 1), w)

(* ---- The pixels ---- *)

macdef MEAN_WHOLE = 1673055u
macdef MEAN_HALF = 836527u

(* A mean laid over a level by the mean alpha, both still sums. *)
fn{} level_over(sum: uint, alpha: uint, below: uint):<> uint =
    (sum * alpha + below * (TAKEN * (TAKEN_LEVELS - alpha)) + MEAN_HALF) / MEAN_WHOLE

fn means_over{l:addr}{b,n,c:int | RUN(b,n,c)}{m:nat | n + n <= m; m <= SUMS_MAX}(
    frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    sums: !arrayptr(uint, l, m),
    seal: uint
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        sums: !arrayptr(uint, l, m),
        i: int(i),
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val low = arrayptr_get_at(sums, i)
            val high = arrayptr_get_at(sums, n + i)
            val a = high >> 16
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val blue = level_over(low land 0xFFFFu, a, below land 255u)
            val green = level_over(high land 0xFFFFu, a, (below >> 8) land 255u)
            val red = level_over(low >> 16, a, (below >> 16) land 255u)
            val alpha = level_over(a, a, below >> 24)
            val p = blue lor (green << 8) lor (red << 16) lor (alpha << 24) lor seal
            val () = array_set_at_gint<Pixel>(frame, b + i, p)
        in
            each(frame, b, n, sums, i + 1, seal)
        end else
            ()
in
    each(frame, b, n, sums, 0, seal)
end

(* The sums of the nine rows around y, radius apart: n columns from the column x of the copy on, which
   may lie outside it, to the first n sums and to the next n. *)
fn columns_summed
    {l1,l2:addr}
    {w,h:pos; k,c,m:nat | w <= PX_MAX; h <= PX_MAX; k <= c; c <= PIXELS_MAX; m <= SUMS_MAX}
    {x:int; n:pos | ~WINDOW_Y_MAX <= x; x <= PX_MAX; n + n <= m; n <= WINDOW_Y_MAX}
    {radius:pos | radius <= PX_MAX}
(
    pf: MUL(h, w, k) | column: !arrayptr(uint, l1, m),
    pixels: !arrayptr(Pixel, l2, c),
    w: int(w),
    h: int(h),
    x: int(x),
    n: int(n),
    y: PxNat,
    radius: int(radius)
):<!wrt> void = let
    (* of the n columns those first .. last are in the copy; one at least is taken *)
    val first = held(~x, n - 1)
    val last = held(w - x, n)
    val x = held(x, w - 1)
    val some = min(max(1, last - first), w - x)
    val () = sums_filled(column, 0, n + n, 0u)

    fn three{at:int | ~PX_SUM_MAX <= at; at <= PX_SUM_MAX}(
        pf: MUL(h, w, k) | column: !arrayptr(uint, l1, m),
        pixels: !arrayptr(Pixel, l2, c),
        at: int(at)
    ):<!wrt> void =
        rows_added(
            column,
            first,
            n + first,
            some,
            pixels,
            held_row(pf | at, w, h) + x,
            held_row(pf | at + radius, w, h) + x,
            held_row(pf | at + 2 * radius, w, h) + x
        )

    val () = three(pf | column, pixels, y - TAPS * radius)
    val () = three(pf | column, pixels, y - radius)
    val () = three(pf | column, pixels, y + 2 * radius)
    val last = first + some
    val low = arrayptr_get_at(column, first)
    val high = arrayptr_get_at(column, n + first)
    val () = sums_filled(column, 0, first, low)
    val () = sums_filled(column, n, first, high)
    val low = arrayptr_get_at(column, last - 1)
    val high = arrayptr_get_at(column, n + last - 1)
    val () = sums_filled(column, last, n - last, low)
in
    sums_filled(column, n + last, n - last, high)
end

implement blur_row(frame, row, _, y, x0, x1, copy, radius, seal) = let
    val+ COPY(pf | left, top, w, h, _, pixels, _, column, sums) = copy
    val k = min(x1 - x0, w)
in
    if k > 0 then let
        (* taps that are the copy's width apart or more all fall on its ends *)
        val apart = min(radius, w)
        val n = k + 2 * TAPS * apart
        val () = columns_summed(
            pf | column,
            pixels,
            w,
            h,
            x0 - left - TAPS * apart,
            n,
            max(0, y - top),
            radius
        )
        val threes = k + 6 * apart
        val () = threes_added(sums, 0, threes, column, 0, apart)
        val () = threes_added(sums, threes, threes, column, n, apart)
        val () = threes_added(column, 0, k, sums, 0, 3 * apart)
        val () = threes_added(column, k, k, sums, threes, 3 * apart)
    in
        means_over(frame, row + x0, k, column, seal)
    end else
        ()
end
