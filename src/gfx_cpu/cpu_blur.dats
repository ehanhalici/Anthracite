(* The blur of cpu_blur.sats. The nine rows of a column are added up first: the rows a radius below the
   ones a sum was made of take all but one of them again, so the sum moves on by one row gained and one
   lost. The sum of nine columns is then that of three neighbouring threes. *)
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

fn no_rows_kept():<> KeptRows = @{x = 0, k = 0, radius = 1, next = 0, done = 0, slot = 0}

(* Room for the kept sums and for the threes of a copy that wide. *)
fn kept_room{w:pos | w <= PX_MAX}(w: int(w)):<> int(KEPT_OF(w)) = 2 * ROWS_KEPT * (w + KEPT_MARGIN)

implement copy_make() =
    COPY(
        mul_make{1,1}() | 0,
        0,
        1,
        1,
        1,
        1,
        mem_array_make_elt<Pixel>(i2sz(1), PIXEL_SEAL),
        no_rows_kept(),
        kept_room(1),
        mem_array_make_elt<uint>(i2sz(kept_room(1)), 0u),
        THREES_ACROSS,
        mem_array_make_elt<uint>(i2sz(THREES_ACROSS), 0u),
        mem_array_make_elt<uint>(i2sz(2 * STRIDE), 0u)
    )

implement copy_free(copy) = let
    val+ ~COPY(_ | _, _, _, _, _, c, pixels, _, m, kept, q, threes, nines) = copy
    val () = mem_array_free<Pixel>(pixels, i2sz(c))
    val () = mem_array_free<uint>(kept, i2sz(m))
    val () = mem_array_free<uint>(threes, i2sz(q))
in
    mem_array_free<uint>(nines, i2sz(2 * STRIDE))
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

(* Room for m numbers or pixels where there is less; what was there is given up. *)
fn{a:t@ype} room_for{l:addr}{n,m:nat | n <= PIXELS_MAX + KEPT_MAX; m <= PIXELS_MAX + KEPT_MAX}(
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

implement rows_beside(radius) = (TAPS + 1) * radius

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

fn box_opened
    {w,h,n:nat | w <= PX_MAX; h <= PX_MAX; n <= PIXELS_MAX}
    {a,b,rows:pos | a <= w; b <= h; rows <= b}
(
    pf: MUL(h, w, n) | copy: &Copy >> _,
    x: PxNat,
    y: PxNat,
    a: int(a),
    b: int(b),
    rows: int(rows)
):<1> void = let
    prval room = mul_make{rows,a}()
    prval () = box_fits(pf, room)
    prval () = mul_elim(room)
    val n = arith_mul{rows,a}(rows, a)
    val+ ~COPY(_ | _, _, _, _, _, c, pixels, _, m, kept, q, threes, nines) = copy
    val pixels = room_for<Pixel>(pixels, c, n, PIXEL_SEAL)
    val kept = room_for<uint>(kept, m, kept_room(a), 0u)
    val threes = room_for<uint>(threes, q, THREES_ACROSS * a, 0u)
in
    copy := COPY(
        room | x,
        y,
        a,
        b,
        rows,
        max(c, n),
        pixels,
        no_rows_kept(),
        max(m, kept_room(a)),
        kept,
        max(q, THREES_ACROSS * a),
        threes,
        nines
    )
end

implement copy_open(pf | copy, w, h, box, rows) = let
    val x = box.x0
    val y = box.y0
    val a = min(box.x1, w) - x
    val b = min(box.y1, h) - y
in
    if a > 0 then
        if b > 0 then
            box_opened(pf | copy, x, y, a, b, min(rows, b))
        else
            ()
    else
        ()
end

(* The rows y .. b of a frame, all of them in the box, to their places in the copy. *)
fun rows_taken
    {m:addr}
    {c:nat | c <= PIXELS_MAX}
    {w,h,n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {x,top,a,k,e:nat; rows:pos | x + a <= w; k <= e; e <= PIXELS_MAX}
    {b:nat | b <= h}
    {y:nat | top <= y; y <= b}
    .<b-y>.
(
    pf: MUL(h, w, n), into: MUL(rows, a, k) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    top: int(top),
    pixels: !arrayptr(Pixel, m, e),
    a: int(a),
    rows: int(rows),
    y: int(y),
    b: int(b)
):<!wrt> void =
    if y < b then let
        val to = row_start(into | (y - top) % rows, a)
        val () = run_copy(frame, row_start(pf | y, w) + x, pixels, to, a)
    in
        rows_taken(pf, into | frame, w, x, top, pixels, a, rows, y + 1, b)
    end else
        ()

implement copy_take(pf | copy, frame, w, a, b) = let
    val+ COPY(into | left, top, cw, ch, rows, _, pixels, _, _, _, _, _, _) = copy
    val y = max(a, top)
    val last = min(b, top + ch)
in
    (* a box that was opened for another frame may be wider than this one *)
    if left + cw <= w then
        if y < last then
            rows_taken(pf, into | frame, w, left, top, pixels, cw, rows, y, last)
        else
            ()
    else
        ()
end

(* ---- Loops over sums ---- *)

(* Two channels of a pixel to a number, sixteen bits apart: 81 levels of 255 stay below 2^16. A
   row of sums has two halves, the first for blue and red, the second for green and alpha. *)
macdef PAIR = 0xFF00FFu
macdef TAKEN = 81u
macdef TAKEN_LEVELS = 20655u

(* The pixels of three rows, n from each start on, to the sums from t on and to those from u on. *)
fn rows_added
    {l1,l2:addr}
    {m,c:nat | m <= KEPT_MAX; c <= PIXELS_MAX}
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
fn sums_filled{l:addr}{m:nat | m <= KEPT_MAX}{t,n:nat | t + n <= m}(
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
    {e,m:nat | e <= KEPT_MAX; m <= KEPT_MAX}
    {t,s,n,apart:nat | t + n <= e; s + n + 2 * apart <= m}
(
    into: !arrayptr(uint, l1, e),
    t: int(t),
    n: int(n),
    sums: !arrayptr(uint, l2, m),
    s: int(s),
    apart: int(apart)
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        into: !arrayptr(uint, l1, e),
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
fn held_row{w,h,rows:pos; k:nat | w <= PX_MAX; h <= PX_MAX; k <= PIXELS_MAX}{y:int}(
    pf: MUL(rows, w, k) | y: int(y),
    w: int(w),
    h: int(h),
    rows: int(rows)
):<> [b:nat | b + w <= k] int(b) = row_start(pf | held(y, h - 1) % rows, w)

(* ---- The pixels ---- *)

macdef MEAN_WHOLE = 1673055u
macdef MEAN_HALF = 836527u
macdef LEVELS_WHOLE = 426629025u

(* A mean laid over a level by the mean alpha, both still sums: what it adds to the level, to the
   nearest. 255 is added for the division, which rounds down only what is not below 0; the numerator
   stays below 2^30, and the compiler divides by a shorter way when it knows that. *)
fn{} level_over(sum: uint, alpha: uint, below: uint):<> uint = let
    val more = (sum - TAKEN * below) * alpha + (LEVELS_WHOLE + MEAN_HALF)
in
    below + (more land 0x3FFFFFFFu) / MEAN_WHOLE - 255u
end

fn means_laid{l:addr}{b,n,c:int | RUN(b,n,c)}{s,u,m:nat | s + n <= m; u + n <= m; m <= KEPT_MAX}(
    frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    sums: !arrayptr(uint, l, m),
    s: int(s),
    u: int(u),
    seal: uint
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        sums: !arrayptr(uint, l, m),
        s: int(s),
        u: int(u),
        i: int(i),
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val low = arrayptr_get_at(sums, s + i)
            val high = arrayptr_get_at(sums, u + i)
            val a = high >> 16
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val blue = level_over(low land 0xFFFFu, a, below land 255u)
            val green = level_over(high land 0xFFFFu, a, (below >> 8) land 255u)
            val red = level_over(low >> 16, a, (below >> 16) land 255u)
            val alpha = level_over(a, a, below >> 24)
            val p = blue lor (green << 8) lor (red << 16) lor (alpha << 24) lor seal
            val () = array_set_at_gint<Pixel>(frame, b + i, p)
        in
            each(frame, b, n, sums, s, u, i + 1, seal)
        end else
            ()
in
    each(frame, b, n, sums, s, u, 0, seal)
end

(* Where every pixel taken is opaque, nothing of the frame shows through: the mean alone. A sum of 81
   levels, half of them more for the rounding, times 6473 / 2^19 is that over 81 exactly. *)
fn{} mean_of(sum: uint):<> uint = ((sum + 40u) * 6473u) >> 19

fn means_put{l:addr}{b,n,c:int | RUN(b,n,c)}{s,u,m:nat | s + n <= m; u + n <= m; m <= KEPT_MAX}(
    frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    sums: !arrayptr(uint, l, m),
    s: int(s),
    u: int(u)
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        sums: !arrayptr(uint, l, m),
        s: int(s),
        u: int(u),
        i: int(i)
    ):<!wrt> void =
        if i < n then let
            val low = arrayptr_get_at(sums, s + i)
            val high = arrayptr_get_at(sums, u + i)
            val blue = mean_of(low land 0xFFFFu)
            val green = mean_of(high land 0xFFFFu)
            val red = mean_of(low >> 16)
            val p = blue lor (green << 8) lor (red << 16) lor PIXEL_SEAL
            val () = array_set_at_gint<Pixel>(frame, b + i, p)
        in
            each(frame, b, n, sums, s, u, i + 1)
        end else
            ()
in
    each(frame, b, n, sums, s, u, 0)
end

(* The least of the n sums of green and alpha from u on: alpha is its upper half. *)
fn least_of{l:addr}{u,n,m:nat | u + n <= m; m <= KEPT_MAX}(
    sums: !arrayptr(uint, l, m),
    u: int(u),
    n: int(n)
):<> uint = let
    fun each{i:nat | i <= n} .<n-i>. (
        sums: !arrayptr(uint, l, m),
        u: int(u),
        n: int(n),
        i: int(i),
        least: uint
    ):<> uint =
        if i < n then let
            val sum = arrayptr_get_at(sums, u + i)
        in
            each(sums, u, n, i + 1, if sum < least then sum else least)
        end else
            least
in
    each(sums, u, n, 0, 0xFFFFFFFFu)
end

(* So many pixels at a time are asked whether all they take is opaque. *)
#define STRETCH 64

(* The means of the n sums at 0 and of the n that follow them, over the n pixels from b on. *)
fun means_over
    {l:addr}
    {b,n,c:int | RUN(b,n,c)}
    {m:nat | n + n <= m; m <= KEPT_MAX}
    {i:nat | i <= n}
    .<n-i>.
(
    frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    sums: !arrayptr(uint, l, m),
    i: int(i),
    seal: uint
):<!wrt> void =
    if i < n then let
        val some = min(STRETCH, n - i)
        val () =
            if least_of(sums, n + i, some) >= (TAKEN_LEVELS << 16) then
                means_put(frame, b + i, some, sums, i, n + i)
            else
                means_laid(frame, b + i, some, sums, i, n + i, seal)
    in
        means_over(frame, b, n, sums, i + some, seal)
    end else
        ()

(* ---- The columns ---- *)

(* The sums of the n columns from t and u on lose the pixels of one row and gain those of another. *)
fn row_changed
    {l1,l2:addr}
    {m,c:nat | m <= KEPT_MAX; c <= PIXELS_MAX}
    {t,u,n:nat | t + n <= u; u + n <= m}
    {lost,gained:nat | lost + n <= c; gained + n <= c}
(
    sums: !arrayptr(uint, l1, m),
    t: int(t),
    u: int(u),
    n: int(n),
    pixels: !arrayptr(Pixel, l2, c),
    lost: int(lost),
    gained: int(gained)
):<!wrt> void = let
    fun each{i:nat | i <= n} .<n-i>. (
        sums: !arrayptr(uint, l1, m),
        t: int(t),
        u: int(u),
        n: int(n),
        pixels: !arrayptr(Pixel, l2, c),
        lost: int(lost),
        gained: int(gained),
        i: int(i)
    ):<!wrt> void =
        if i < n then let
            val p = arrayptr_get_at(pixels, lost + i)
            val q = arrayptr_get_at(pixels, gained + i)
            val low = arrayptr_get_at(sums, t + i) + (q land PAIR) - (p land PAIR)
            val high = arrayptr_get_at(sums, u + i) + ((q >> 8) land PAIR) - ((p >> 8) land PAIR)
            val () = arrayptr_set_at(sums, t + i, low)
            val () = arrayptr_set_at(sums, u + i, high)
        in
            each(sums, t, u, n, pixels, lost, gained, i + 1)
        end else
            ()
in
    each(sums, t, u, n, pixels, lost, gained, 0)
end

(* Which columns of the copy a row of a blur needs: some of them from x on. Of its n places the first
   ones, and those after first + some, are beside the copy and hold what is at its edge. *)
typedef Columns(w:int,n:int) = [x,some,first:int |
    0 <= x;
    0 < some;
    x + some <= w;
    0 <= first;
    first + some <= n
] @{
    x = int(x),
    some = int(some),
    first = int(first)
}

fn columns_of
    {w:pos | w <= PX_MAX}
    {x:int; n:pos | ~WINDOW_Y_MAX <= x; x <= PX_MAX; n <= WINDOW_Y_MAX}
(w: int(w), x: int(x), n: int(n)):<> Columns(w, n) = let
    val first = held(~x, n - 1)
    val last = held(w - x, n)
    val x = held(x, w - 1)
in
    @{x = x, some = min(max(1, last - first), w - x), first = first}
end

(* A row of sums that has the columns first .. first + some gets the ones beside them. *)
fn ends_held
    {l:addr}
    {m:nat | m <= KEPT_MAX}
    {t,n,first:nat; some:pos | t + n <= m; first + some <= n}
(
    sums: !arrayptr(uint, l, m),
    t: int(t),
    n: int(n),
    first: int(first),
    some: int(some)
):<!wrt> void = let
    val last = first + some
    val () = sums_filled(sums, t, first, arrayptr_get_at(sums, t + first))
in
    sums_filled(sums, t + last, n - last, arrayptr_get_at(sums, t + last - 1))
end

(* The sums of the nine rows around y, radius apart, in the kept row at t (blue and red) and u. *)
fn columns_summed
    {l1,l2:addr}
    {w,h,rows:pos; k,c,m:nat | w <= PX_MAX; h <= PX_MAX; k <= c; c <= PIXELS_MAX; m <= KEPT_MAX}
    {x,some,t,u:nat | x + some <= w; t + some <= u; u + some <= m}
    {radius:pos | radius <= PX_MAX}
(
    pf: MUL(rows, w, k) | kept: !arrayptr(uint, l1, m),
    t: int(t),
    u: int(u),
    pixels: !arrayptr(Pixel, l2, c),
    w: int(w),
    h: int(h),
    rows: int(rows),
    x: int(x),
    some: int(some),
    y: PxNat,
    radius: int(radius)
):<!wrt> void = let
    fn three{at:int | ~PX_SUM_MAX <= at; at <= PX_SUM_MAX}(
        pf: MUL(rows, w, k) | kept: !arrayptr(uint, l1, m),
        pixels: !arrayptr(Pixel, l2, c),
        at: int(at)
    ):<!wrt> void =
        rows_added(
            kept,
            t,
            u,
            some,
            pixels,
            held_row(pf | at, w, h, rows) + x,
            held_row(pf | at + radius, w, h, rows) + x,
            held_row(pf | at + 2 * radius, w, h, rows) + x
        )

    val () = sums_filled(kept, t, some, 0u)
    val () = sums_filled(kept, u, some, 0u)
    val () = three(pf | kept, pixels, y - TAPS * radius)
    val () = three(pf | kept, pixels, y - radius)
in
    three(pf | kept, pixels, y + 2 * radius)
end

(* The same sums from those of the row radius above. *)
fn columns_moved
    {l1,l2:addr}
    {w,h,rows:pos; k,c,m:nat | w <= PX_MAX; h <= PX_MAX; k <= c; c <= PIXELS_MAX; m <= KEPT_MAX}
    {x,some,t,u:nat | x + some <= w; t + some <= u; u + some <= m}
    {radius:pos | radius <= PX_MAX}
(
    pf: MUL(rows, w, k) | kept: !arrayptr(uint, l1, m),
    t: int(t),
    u: int(u),
    pixels: !arrayptr(Pixel, l2, c),
    w: int(w),
    h: int(h),
    rows: int(rows),
    x: int(x),
    some: int(some),
    y: PxNat,
    radius: int(radius)
):<!wrt> void = let
    val lost = held_row(pf | y - (TAPS + 1) * radius, w, h, rows) + x
    val gained = held_row(pf | y + TAPS * radius, w, h, rows) + x
in
    row_changed(kept, t, u, some, pixels, lost, gained)
end

(* ---- The rows ---- *)

(* The k pixels from b on, from the sums of the n columns around them (at t, and at u for the second
   half): the sums of three columns, apart from each other, and of three such threes. *)
fun strides
    {l1,l2,l3:addr}
    {b,k,c:int | RUN(b,k,c)}
    {m,q:nat | m <= KEPT_MAX; q <= THREES_MAX}
    {apart:pos}
    {t,u:nat | t + k + 8 * apart <= m; u + k + 8 * apart <= m; k + 6 * apart <= q}
    {i:nat | i <= k}
    .<k-i>.
(
    frame: &(@[Pixel][c]),
    b: int(b),
    k: int(k),
    kept: !arrayptr(uint, l1, m),
    t: int(t),
    u: int(u),
    threes: !arrayptr(uint, l2, q),
    nines: !arrayptr(uint, l3, 2 * STRIDE),
    apart: int(apart),
    i: int(i),
    seal: uint
):<!wrt> void =
    if i < k then let
        val n = min(STRIDE, k - i)
        val wide = n + 6 * apart
        val () = threes_added(threes, 0, wide, kept, t + i, apart)
        val () = threes_added(nines, 0, n, threes, 0, 3 * apart)
        val () = threes_added(threes, 0, wide, kept, u + i, apart)
        val () = threes_added(nines, n, n, threes, 0, 3 * apart)
        val () = means_over(frame, b + i, n, nines, 0, seal)
    in
        strides(frame, b, k, kept, t, u, threes, nines, apart, i + n, seal)
    end else
        ()

(* Where the kept row of a slot begins, for n places in each half, and where its second half does. *)
fn kept_row{w,n:pos; r:pos | w <= PX_MAX; n <= 9 * w; r > ROWS_KEPT || n <= w + KEPT_MARGIN}(
    w: int(w),
    n: int(n),
    radius: int(r),
    slot: natLt(ROWS_KEPT)
):<> [t,u:nat | t + n <= u; u + n <= KEPT_OF(w)] @(int(t), int(u)) =
    if radius <= ROWS_KEPT then let
        prval half = mul_make{ROWS_KEPT,w}()
        prval () = mul_elim(half)
        val t = row_start(half | slot, w) + KEPT_MARGIN * slot
    in
        @(t, ROWS_KEPT * (w + KEPT_MARGIN) + t)
    end else
        @(0, n)

fn slot_after(slot: natLt(ROWS_KEPT), radius: PxPos):<> natLt(ROWS_KEPT) =
    if slot + 1 < min(radius, ROWS_KEPT) then
        slot + 1
    else
        0

(* The rows y .. b; done rows above them left their sums. The slot after the last one. *)
fun rows_blurred
    {w,h,n,c:int | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; 0 <= n; n <= c; c <= PIXELS_MAX}
    {l,l1,l2,l3:addr}
    {cw,ch,held:pos;
        e,room,m,q:nat |
        cw <= PX_MAX;
        ch <= PX_MAX;
        e <= room;
        room <= PIXELS_MAX;
        KEPT_OF(cw) <= m;
        m <= KEPT_MAX;
        THREES_ACROSS * cw <= q;
        q <= THREES_MAX
    }
    {x:nat; k,apart,r:pos | x + k <= w; k <= cw; apart <= cw; apart <= r; r <= PX_MAX}
    {b:nat | b <= h}
    {y:nat | y <= b}
    .<b-y>.
(
    pf: MUL(h, w, n), of_copy: MUL(held, cw, e) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    k: int(k),
    y: int(y),
    b: int(b),
    done: PxNat,
    slot: natLt(ROWS_KEPT),
    top: PxNat,
    cw: int(cw),
    ch: int(ch),
    held: int(held),
    pixels: !arrayptr(Pixel, l, room),
    kept: !arrayptr(uint, l1, m),
    threes: !arrayptr(uint, l2, q),
    nines: !arrayptr(uint, l3, 2 * STRIDE),
    columns: Columns(cw, k + 8 * apart),
    apart: int(apart),
    radius: int(r),
    seal: uint
):<!wrt> natLt(ROWS_KEPT) =
    if y < b then let
        val n = k + 2 * TAPS * apart
        val from = columns.x
        val first = columns.first
        val some = columns.some
        val @(t, u) = kept_row(cw, n, radius, slot)
        val at = max(0, y - top)
        val () =
            if radius <= min(ROWS_KEPT, min(done, at)) then
                columns_moved(
                    of_copy | kept,
                    t + first,
                    u + first,
                    pixels,
                    cw,
                    ch,
                    held,
                    from,
                    some,
                    at,
                    radius
                )
            else
                columns_summed(
                    of_copy | kept,
                    t + first,
                    u + first,
                    pixels,
                    cw,
                    ch,
                    held,
                    from,
                    some,
                    at,
                    radius
                )
        val () = ends_held(kept, t, n, first, some)
        val () = ends_held(kept, u, n, first, some)
        val row = row_start(pf | y, w) + x
        val () = strides(frame, row, k, kept, t, u, threes, nines, apart, 0, seal)
    in
        rows_blurred(
            pf, of_copy | frame,
            w,
            x,
            k,
            y + 1,
            b,
            min(done, PX_MAX_VALUE - 1) + 1,
            slot_after(slot, radius),
            top,
            cw,
            ch,
            held,
            pixels,
            kept,
            threes,
            nines,
            columns,
            apart,
            radius,
            seal
        )
    end else
        slot

(* The rows that are kept, when they are those of the blur painted now, down to its row y. *)
fn kept_for(rows: KeptRows, x: PxNat, k: PxNat, radius: PxPos, y: PxNat):<> KeptRows =
    if rows.x = x andalso rows.k = k andalso rows.radius = radius andalso rows.next = y then
        rows
    else
        @{x = x, k = k, radius = radius, next = y, done = 0, slot = 0}

implement blur_rows(pf | frame, w, x, k, a, b, copy, radius, seal) = let
    val+ @COPY(of_copy | left, top, cw, ch, held, _, pixels, rows, _, kept, _, threes, nines) = copy
    val k = min(k, cw)
    val before = kept_for(rows, x, k, radius, a)
    (* taps that are the copy's width apart or more all fall on its ends *)
    val apart = min(radius, cw)
in
    if k > 0 then let
        val columns = columns_of(cw, x - left - TAPS * apart, k + 2 * TAPS * apart)
        val slot = rows_blurred(
            pf, of_copy | frame,
            w,
            x,
            k,
            a,
            b,
            before.done,
            before.slot,
            top,
            cw,
            ch,
            held,
            pixels,
            kept,
            threes,
            nines,
            columns,
            apart,
            radius,
            seal
        )
        val done = min(before.done + (b - a), PX_MAX_VALUE)
        val () = rows := @{x = x, k = k, radius = radius, next = b, done = done, slot = slot}
    in
        fold@(copy)
    end else
        fold@(copy)
end
