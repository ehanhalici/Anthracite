(* The shape of cpu_round.sats. Distances are in pixels from the middle of the shape, which lies on
   the edge of a pixel or on its centre. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "os/cstr.sats"
staload "gfx/draw_types.sats"
staload "gfx_cpu/cpu_ink.sats"
staload _ = "gfx_cpu/cpu_ink.dats"
staload "gfx_cpu/cpu_rows.sats"
staload "gfx_cpu/cpu_round.sats"

fn lesser(a: double, b: double):<> double = if a <= b then a else b

fn greater(a: double, b: double):<> double = if a >= b then a else b

(* The three-term step of GLSL: 0 below a, 1 above b, smooth between. *)
fn smooth_step(a: double, b: double, v: double):<> double =
    if v <= a then
        0.0
    else if v >= b then
        1.0
    else let
        val t = (v - a) / (b - a)
    in
        t * t * (3.0 - 2.0 * t)
    end

fn size_of(v: double):<> double = if v < 0.0 then ~v else v

(* ---- Square roots, by Newton's step from a near guess ---- *)

fn root_step(square: double, guess: double):<> double = 0.5 * (guess + square / guess)

(* The length of (a, b), both above 0: the guess is within a twelfth, and three steps leave less than
   one part in 10^9. *)
fn length_of(a: double, b: double):<> double = let
    val square = a * a + b * b
    val guess = greater(a, b) + 0.4 * lesser(a, b)
in
    root_step(square, root_step(square, root_step(square, guess)))
end

(* Half of the chord of a circle at a distance from its middle: from below and from above. *)
typedef Reach = @{
    within = double,
    beyond = double
}

fn chord(radius: double, distance: double):<> Reach =
    if radius <= distance then
        @{within = 0.0, beyond = 0.0}
    else let
        val square = (radius - distance) * (radius + distance)
        val beyond =
            root_step(square, root_step(square, root_step(square, root_step(square, radius))))
    in
        @{within = square / beyond, beyond = beyond}
    end

(* ---- What the whole shape has in common ---- *)

(* A softness of one pixel at most is the smoothing of a hard edge, half a pixel both ways. *)
fn fade_start(softness: WindowH):<> double =
    if softness > 1 then
        ~0.5 * n_i2d(softness)
    else
        ~0.5

fn fade_end(softness: WindowH):<> double = if softness > 1 then n_i2d(softness) else 0.5

implement round_rim(softness) = if softness > 1 then softness else 0

implement round_plan(s) = let
    val half_w = 0.5 * n_i2d(s.w)
    val half_h = 0.5 * n_i2d(s.h)
    val most = lesser(half_w, half_h)
    val fade = fade_start(s.softness)
    val pad = n_i2d(round_rim(s.softness))
    val border = n_i2d(s.border)
in
    @{
        center_x = n_i2d(s.x) + half_w,
        center_y = n_i2d(s.y) + half_h,
        half_w = half_w,
        half_h = half_h,
        top_left = lesser(n_i2d(s.top_left), most),
        top_right = lesser(n_i2d(s.top_right), most),
        bottom_right = lesser(n_i2d(s.bottom_right), most),
        bottom_left = lesser(n_i2d(s.bottom_left), most),
        fade = fade,
        gone = fade_end(s.softness),
        border = border,
        plain =
            if s.border > 0 then
                lesser(fade, ~border - 0.5)
            else
                fade,
        line = shares_of_pixel(s.border_color),
        top = shares_of_pixel(s.top),
        bottom = shares_of_pixel(s.bottom),
        first_row = n_i2d(s.y) - pad,
        rows = n_i2d(s.h) + 2.0 * pad
    }
end

(* ---- One pixel ---- *)

fn faded(c: Shares, share: double):<> Shares =
    @{red = c.red * share, green = c.green * share, blue = c.blue * share, alpha = c.alpha * share}

fn sum_of(a: Shares, b: Shares):<> Shares =
    @{
        red = a.red + b.red,
        green = a.green + b.green,
        blue = a.blue + b.blue,
        alpha = a.alpha + b.alpha
    }

(* The ink at a distance from the edge (below 0 inside), over the colour of the row: the border lies on
   the colour, and both fade out together. *)
fn ink_at(k: RoundPlan, color: Shares, distance: double):<> Ink = let
    val stays = 1.0 - smooth_step(k.fade, k.gone, distance)
in
    if k.border > 0.0 then let
        val share = smooth_step(~k.border - 0.5, ~k.border + 0.5, distance)
        val line = faded(shares_multiplied(k.line), share)
    in
        ink_of_shares(faded(sum_of(line, faded(color, 1.0 - line.alpha)), stays))
    end else
        ink_of_shares(faded(color, stays))
end

(* ---- One row ---- *)

(* One side of a row: how far its corner goes in (radius), and how far the row is above the middle of
   the corner's circle (over, below 0 beside the straight side). *)
typedef Side = @{
    half = double,
    radius = double,
    over = double
}

fn distance_at(s: Side, x: double):<> double = let
    val beside = x - s.half + s.radius
in
    if beside > 0.0 andalso s.over > 0.0 then
        length_of(beside, s.over) - s.radius
    else
        greater(beside, s.over) - s.radius
end

(* How far from the middle the pixels of the row all have the ink of the middle: up to the corner, or
   up to where the border and the fading begin. *)
fn even_reach(k: RoundPlan, s: Side):<> double =
    if s.over - s.radius > k.plain then
        s.half - s.radius + lesser(s.over, 0.0)
    else if s.over <= 0.0 then
        s.half + k.plain
    else
        s.half - s.radius + (chord(s.radius + k.plain, s.over)).within

(* How far from the middle there is anything to draw. *)
fn far_reach(k: RoundPlan, s: Side):<> double =
    if s.over <= 0.0 then
        s.half + k.gone
    else
        s.half - s.radius + (chord(s.radius + k.gone, s.over)).beyond

(* The first pixel whose centre is at or after a place, in lo .. hi. *)
fn pixel_from{lo,hi:nat | lo <= hi}(
    v: double,
    lo: int(lo),
    hi: int(hi)
):<> [r:nat | lo <= r; r <= hi] int(r) =
    if v <= n_i2d(lo) then
        lo
    else if v >= n_i2d(hi) then
        hi
    else let
        val p = int_word(n_d2i(~n_floor(0.5 - v)))
    in
        if p <= lo then lo else if p >= hi then hi else p
    end

fun edge_pixels
    {row,w,c:int | RUN(row,w,c)}
    {x1:nat | x1 <= w; w <= PX_MAX}
    {x:nat | x <= x1}
    .<x1-x>.
(
    frame: &(@[Pixel][c]),
    row: int(row),
    w: int(w),
    x: int(x),
    x1: int(x1),
    k: RoundPlan,
    s: Side,
    color: Shares,
    seal: uint
):<!wrt> void =
    if x < x1 then let
        val from_middle = n_i2d(x) + 0.5 - k.center_x
        val ink = ink_at(k, color, distance_at(s, size_of(from_middle)))
        val below = array_get_at_gint<Pixel>(frame, row + x)
        val () = array_set_at_gint<Pixel>(frame, row + x, over_ink(below, ink, seal))
    in
        edge_pixels(frame, row, w, x + 1, x1, k, s, color, seal)
    end else
        ()

fn side_of(k: RoundPlan, radius: double, from_middle: double):<> Side =
    @{half = k.half_w, radius = radius, over = from_middle - k.half_h + radius}

implement round_row(frame, row, w, y, x0, x1, k, seal) = let
    val at = n_i2d(y) + 0.5
    val from_middle = at - k.center_y
    val upper = from_middle < 0.0
    val away = size_of(from_middle)
    val left = side_of(k, if upper then k.top_left else k.bottom_left, away)
    val right = side_of(k, if upper then k.top_right else k.bottom_right, away)
    val t = lesser(greater((at - k.first_row) / k.rows, 0.0), 1.0)
    val color = shares_multiplied(shares_between(k.top, k.bottom, t))
    val middle = pixel_from(k.center_x, x0, x1)
    val first = pixel_from(k.center_x - far_reach(k, left), x0, middle)
    val even = pixel_from(k.center_x - even_reach(k, left), first, middle)
    val last = pixel_from(k.center_x + far_reach(k, right), middle, x1)
    val odd = pixel_from(k.center_x + even_reach(k, right), middle, last)
    val () = edge_pixels(frame, row, w, first, even, k, left, color, seal)
    val () = run_paint(frame, row + even, odd - even, ink_at(k, color, away - k.half_h), seal)
in
    edge_pixels(frame, row, w, odd, last, k, right, color, seal)
end
