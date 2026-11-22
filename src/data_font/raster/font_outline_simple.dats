#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"


#define FONT_MAX_POINTS 3000
#define FONT_OUTLINE_INITIAL_POINTS 3200

(* Decoding simple TrueType contours. *)
staload "data_font/resources/private/font_storage.sats"
staload "data_font/raster/private/font_math.sats"
staload "data_font/raster/private/font_outline_simple.sats"

fun delta_of(short: int, same: int, byte: int, word: int): int =
  if short = 1 then (if same = 1 then byte else isub(0, byte)) else (if same = 1 then 0 else word)
fun adv_p(short: int, same: int, p: int): int =
  if short = 1 then iadd(p, 1) else if same = 1 then p else iadd(p, 2)

(* Counted scans: left is the number of iterations still to run, the plain
   cursors advance in step with it. The glyph owns the end words eb .. eb+ncont-1 and
   the point words base .. base+np-1, both proven below the table capacities. *)
fun read_ends_walk {k,i,eb,nc:nat | i + k <= nc; eb + nc <= CONTOUR_CAP} .<k>. (
  left: int(k), f: !Font, i: int(i), nc: int(nc), p: int, base: int, eb: int(eb)
): int =
  if left = 0 then p
  else let
    val e = file_u16(f, p)
    val () = end_set(f, eb + i, base + e)
  in
    read_ends_walk(left - 1, f, i + 1, nc, p + 2, base, eb)
  end

fun flag_put {l,k,i,np,base:nat | i + k + l <= np; base + np <= POINT_LIMIT} .<l>. (
  left: int(l), f: !Font, k: int(k), i: int(i), np: int(np), base: int(base), flg: int
): void =
  if left = 0 then ()
  else let
    val () = set_fl(f, base + i + k, flg)
  in
    flag_put(left - 1, f, k + 1, i, np, base, flg)
  end

(* One flag byte repeats rep >= 1 times; the step is a proven positive amount
   that stays within the np points, so n - i decreases. *)
fun repeat_of {r0:int} (rep0: int(r0)): [r:int | r >= 1] int(r) =
  if rep0 < 0 then 1 else rep0 + 1

fun step_of {i,n,r:nat | i < n; r >= 1} (i: int(i), np: int(n), rep: int(r)): [s:int | s >= 1; s <= n - i] int(s) =
  if i + rep > np then np - i else rep

fun flag_run {i,n,base:nat | i <= n; base + n <= POINT_LIMIT} .<n-i>. (
  f: !Font, i: int(i), np: int(n), p: int, base: int(base)
): int =
  if i >= np then p
  else let
    val flg = file_u8(f, p)
    val rep0 = airlock_int(if bit(flg, 8) = 1 then file_u8(f, p + 1) else 0)
    val rep = repeat_of(rep0)
    val p2 = (if bit(flg, 8) = 1 then iadd(p, 2) else iadd(p, 1)) : int
    val step = step_of(i, np, rep)
    val () = flag_put(step, f, 0, i, np, base, flg)
  in
    flag_run(f, i + step, np, p2, base)
  end

fun xs_loop_walk {k,i,np,base:nat | i + k <= np; base + np <= POINT_LIMIT} .<k>. (
  left: int(k), f: !Font, i: int(i), np: int(np), p: int, x: int, base: int(base)
): int =
  if left = 0 then p
  else let
    val flg = pt_on(f, base + i)
    val short = bit(flg, 2)
    val same = bit(flg, 16)
    val dx = delta_of(short, same, file_u8(f, p), file_i16(f, p))
    val p2 = adv_p(short, same, p)
    val () = set_x(f, base + i, iadd(x, dx))
  in
    xs_loop_walk(left - 1, f, i + 1, np, p2, iadd(x, dx), base)
  end

fun ys_loop_walk {k,i,np,base:nat | i + k <= np; base + np <= POINT_LIMIT} .<k>. (
  left: int(k), f: !Font, i: int(i), np: int(np), p: int, y: int, base: int(base), dx: double, dy: double, xx: double, yy: double, xy: double, yx: double
): void =
  if left = 0 then ()
  else let
    val flg = pt_on(f, base + i)
    val short = bit(flg, 4)
    val same = bit(flg, 32)
    val dyb = delta_of(short, same, file_u8(f, p), file_i16(f, p))
    val p2 = adv_p(short, same, p)
    val rx = pt_x(f, base + i)
    val ry = iadd(y, dyb)
    val nx = iround(xx * n_i2d(rx) + xy * n_i2d(ry) + dx)
    val ny = iround(yx * n_i2d(rx) + yy * n_i2d(ry) + dy)
    val () = pt_set(f, base + i, nx, ny, bit(flg, 1))
  in
    ys_loop_walk(left - 1, f, i + 1, np, p2, ry, base, dx, dy, xx, yy, xy, yx)
  end

fun decode_points {np,base:nat | base + np <= POINT_LIMIT} (
  f: !Font, p2: int, base: int(base), np: int(np), dx: double, dy: double, xx: double, yy: double, xy: double, yx: double
): void = let
  val p3 = flag_run(f, 0, np, p2, base)
  val p4 = xs_loop_walk(np, f, 0, np, p3, 0, base)
in
  ys_loop_walk(np, f, 0, np, p4, 0, base, dx, dy, xx, yy, xy, yx)
end

(* The last contour end fixes the glyph's point count: one check that it is a non-empty run of
   at most 3000 points below the 3200-point limit, otherwise the glyph is rejected untouched. *)
fun decode_run {eb,nc,base:nat | eb + nc <= CONTOUR_CAP; nc >= 1; base <= POINT_LIMIT} (
  f: !Font, p1: int, base: int(base), eb: int(eb), nc: int(nc),
  dx: double, dy: double, xx: double, yy: double, xy: double, yx: double
): void = let
  val ninstr = file_u16(f, p1)
  val p2 = p1 + 2 + ninstr
  val np = airlock_int(end_get(f, eb + nc - 1) - base + 1)
in
  if np <= 0 then ()
  else if np > FONT_MAX_POINTS then ()
  else if base + np >= FONT_OUTLINE_INITIAL_POINTS then ()
  else let
    val () = decode_points(f, p2, base, np, dx, dy, xx, yy, xy, yx)
    val () = font_set_contour_count(f, eb + nc)
  in
    font_set_point_count(f, base + np)
  end
end

(* A glyph that asks for more contours than the end table holds is rejected. *)
implement decode_simple(f, p0, ncont, dx, dy, xx, yy, xy, yx) = let
  val base = font_get_point_count(f)
  val eb = font_get_contour_count(f)
  val nc = airlock_int(ncont)
in
  if nc <= 0 then ()
  else if eb + nc > 512 then ()
  else let
    val p1 = read_ends_walk(nc, f, 0, nc, p0, base, eb)
  in
    decode_run(f, p1, base, eb, nc, dx, dy, xx, yy, xy, yx)
  end
end
