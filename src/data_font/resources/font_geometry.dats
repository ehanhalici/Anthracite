#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"
#include "foundation/saturating.hats"
#include "foundation/arith_strict.hats"

#define FONT_OUTLINE_INITIAL_POINTS 3200

(* Quadratic contour expansion and edge construction. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_math.sats"
staload "data_font/private/font_geometry.sats"

(* Quadratic subdivision halves the curve depth times: depth is the measure. The midpoints are
   halves of sums of two coordinates, whose range the types do not state (iround is untyped), so
   they are the exact 64-bit halves of foundation/saturating.hats. *)
fun quad_subdiv{d:nat} .<d>. (
    f: !Font,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    x2: int,
    y2: int,
    depth: int(d)
):<!ntm,!wrt> void =
    if depth = 0 then
        edge_push(f, x0, y0, x2, y2)
    else let
        val mx01 = half_sum_toward_zero(x0, x1)
        val my01 = half_sum_toward_zero(y0, y1)
        val mx12 = half_sum_toward_zero(x1, x2)
        val my12 = half_sum_toward_zero(y1, y2)
        val mx = half_sum_toward_zero(mx01, mx12)
        val my = half_sum_toward_zero(my01, my12)
        val () = quad_subdiv(f, x0, y0, mx01, my01, mx, my, arith_sub(depth, 1))
    in
        quad_subdiv(f, mx, my, mx12, my12, x2, y2, arith_sub(depth, 1))
    end

(* The expanded contour lives at words 3200..4699 of the point tables (at most 1500
   points) and the rotated copy at 5200..6699: both regions end below the 8192-word
   tables, so their indices are proven from the expansion count. *)
typedef ExpCount = [n:nat | n <= 1500] int(n)

(* A contour that expands past 1500 points keeps its first 1500 (the table is full). *)
fn push_out{n:nat | n <= 1500}(f: !Font, n: int(n), x: int, y: int, on: int):<!wrt> ExpCount =
    if n >= 1500 then
        n
    else let
        val () = pt_set(f, arith_add(FONT_OUTLINE_INITIAL_POINTS, n), x, y, on)
    in
        arith_add(n, 1)
    end

(* The distance of a coordinate from the glyph box edge, taken in doubles: a coordinate is exact
   in a double, and so is a whole-coordinate edge, whose difference is then the int one. *)
fn pix_x(x: int, minx: double, sc: double):<1> int =
    saturating_sum(iround((n_i2d(x) - minx) * sc), 8)

fn pix_y(y: int, maxy: double, sc: double):<1> int =
    saturating_sum(iround((maxy - n_i2d(y)) * sc), 8)

fn emit_xy(
    f: !Font,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    edge_push(f, pix_x(x0, minx, sc), pix_y(y0, maxy, sc), pix_x(x1, minx, sc), pix_y(y1, maxy, sc))

(* Counted scans: left is the number of iterations still to run. *)
fun rot_copy_walk{k,i,n,s:nat | i + k <= n; n <= 1500; s < n} .<k>. (
    left: int(k),
    f: !Font,
    n: int(n),
    s: int(s),
    i: int(i)
):<1> void =
    if left = 0 then
        ()
    else let
        val src = arith_add(FONT_OUTLINE_INITIAL_POINTS, font_mod(arith_add(s, i), n))
        val () = pt_set(f, arith_add(5200, i), pt_x(f, src), pt_y(f, src), pt_on(f, src))
    in
        rot_copy_walk(arith_sub(left, 1), f, n, s, arith_add(i, 1))
    end

fun rot_back_walk{k,i,n:nat | i + k <= n; n <= 1500} .<k>. (
    left: int(k),
    f: !Font,
    n: int(n),
    i: int(i)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val from = arith_add(5200, i)
        val () = pt_set(
            f,
            arith_add(FONT_OUTLINE_INITIAL_POINTS, i),
            pt_x(f, from),
            pt_y(f, from),
            pt_on(f, from)
        )
    in
        rot_back_walk(arith_sub(left, 1), f, n, arith_add(i, 1))
    end

fun find_on_walk{k,i,n:nat | i + k <= n; n <= 1500; n > 0} .<k>. (
    left: int(k),
    f: !Font,
    n: int(n),
    i: int(i)
):<> [s:nat | s < n] int(s) =
    if left = 0 then
        0
    else if pt_on(f, arith_add(FONT_OUTLINE_INITIAL_POINTS, i)) <> 0 then
        i
    else
        find_on_walk(arith_sub(left, 1), f, n, arith_add(i, 1))

fn push_mid{a,c:nat | a < POINT_CAP; c < POINT_CAP}(
    f: !Font,
    n: ExpCount,
    prev_i: int(a),
    curr_i: int(c)
):<!wrt> ExpCount = let
    val mx = half_sum_toward_zero(pt_x(f, prev_i), pt_x(f, curr_i))
    val my = half_sum_toward_zero(pt_y(f, prev_i), pt_y(f, curr_i))
in
    push_out(f, n, mx, my, 1)
end

fn push_mid_if{a,c:nat | a < POINT_CAP; c < POINT_CAP}(
    f: !Font,
    n: ExpCount,
    curr_on: int,
    prev_on: int,
    prev_i: int(a),
    curr_i: int(c)
):<1> ExpCount =
    if ieq(curr_on, 0) andalso ieq(prev_on, 0) then
        push_mid(f, n, prev_i, curr_i)
    else
        n

(* The contour covers the points a..a+c-1 of the decoded table (a + c <= 3200): k walks it. *)
fun contour_loop{l,k,c,a:nat | k + l == c; a + c <= 3200; c >= 1} .<l>. (
    left: int(l),
    f: !Font,
    k: int(k),
    clen: int(c),
    a: int(a),
    n: ExpCount
):<1> ExpCount =
    if left = 0 then
        n
    else let
        val curr_i = arith_add(a, k)
        val prev_k = font_mod(arith_sub(arith_add(k, clen), 1), clen)
        val prev_i = arith_add(a, prev_k)
        val curr_on = pt_on(f, curr_i)
        val prev_on = pt_on(f, prev_i)
        val n2 = push_mid_if(f, n, curr_on, prev_on, prev_i, curr_i)
        val n3 = push_out(f, n2, pt_x(f, curr_i), pt_y(f, curr_i), curr_on)
    in
        contour_loop(arith_sub(left, 1), f, arith_add(k, 1), clen, a, n3)
    end

fn expand_contour{a,b:nat | a <= b; b < 3200}(f: !Font, a: int(a), b: int(b)):<1> ExpCount = let
    val clen = arith_add(arith_sub(b, a), 1)
in
    if clen < 2 then
        0
    else
        contour_loop(clen, f, 0, clen, a, 0)
end

fn emit_line_at{n,i:nat | 0 < n; i < n; n <= 1500}(
    f: !Font,
    i: int(i),
    n: int(n),
    minx: double,
    maxy: double,
    sc: double
):<1> void = let
    val p0 = arith_add(FONT_OUTLINE_INITIAL_POINTS, font_mod(i, n))
    val p1 = arith_add(FONT_OUTLINE_INITIAL_POINTS, font_mod(arith_add(i, 1), n))
in
    emit_xy(f, pt_x(f, p0), pt_y(f, p0), pt_x(f, p1), pt_y(f, p1), minx, maxy, sc)
end

fn emit_curve_at{n,i:nat | 0 < n; i < n; n <= 1500}(
    f: !Font,
    i: int(i),
    n: int(n),
    minx: double,
    maxy: double,
    sc: double
):<1> void = let
    val q0 = arith_add(FONT_OUTLINE_INITIAL_POINTS, font_mod(i, n))
    val q1 = arith_add(FONT_OUTLINE_INITIAL_POINTS, font_mod(arith_add(i, 1), n))
    val q2 = arith_add(FONT_OUTLINE_INITIAL_POINTS, font_mod(arith_add(i, 2), n))
    val x0 = pt_x(f, q0)
    val y0 = pt_y(f, q0)
    val x1 = pt_x(f, q1)
    val y1 = pt_y(f, q1)
    val x2 = pt_x(f, q2)
    val y2 = pt_y(f, q2)
in
    quad_subdiv(
        f,
        pix_x(x0, minx, sc),
        pix_y(y0, maxy, sc),
        pix_x(x1, minx, sc),
        pix_y(y1, maxy, sc),
        pix_x(x2, minx, sc),
        pix_y(y2, maxy, sc),
        4
    )
end

(* A line step consumes one point, a curve step two: left counts the points
   still to visit, i + left stays within the n expanded points. *)
fun contour_walk{k,i,n:nat | i + k <= n; 0 < n; n <= 1500} .<k>. (
    left: int(k),
    f: !Font,
    i: int(i),
    n: int(n),
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    if left = 0 then
        ()
    else if pt_on(f, arith_add(FONT_OUTLINE_INITIAL_POINTS, font_mod(arith_add(i, 1), n))) <> 0
    then let
        val () = emit_line_at(f, i, n, minx, maxy, sc)
    in
        contour_walk(arith_sub(left, 1), f, arith_add(i, 1), n, minx, maxy, sc)
    end else let
        val () = emit_curve_at(f, i, n, minx, maxy, sc)
    in
        if left >= 2 then
            contour_walk(arith_sub(left, 2), f, arith_add(i, 2), n, minx, maxy, sc)
        else
            ()
    end

fn walk_contour(f: !Font, n: ExpCount, minx: double, maxy: double, sc: double):<1> void =
    if n > 1 then
        contour_walk(n, f, 0, n, minx, maxy, sc)
    else
        ()

(* Rotate the expanded contour so it starts at an on-curve point. *)
fn rotate_to_on(f: !Font, n1: ExpCount):<1> void =
    if n1 <= 0 then
        ()
    else let
        val s = find_on_walk(n1, f, n1, 0)
    in
        if s <> 0 then let
            val () = rot_copy_walk(n1, f, n1, s, 0)
        in
            rot_back_walk(n1, f, n1, 0)
        end else
            ()
    end

fn draw_contour{a,b:nat | a <= b; b < 3200}(
    f: !Font,
    a: int(a),
    b: int(b),
    minx: double,
    maxy: double,
    sc: double
):<1> void = let
    val n1 = expand_contour(f, a, b)
    val () = rotate_to_on(f, n1)
in
    walk_contour(f, n1, minx, maxy, sc)
end

(* A contour is the run prev+1 .. b of the decoded points, prev being the end of the contour
   before it (~1 for the first). The ends were read back from the word table: one check per
   contour that it is a non-empty run inside the np decoded points; a contour that is not is
   rejected (not drawn). prev < b is tested first, so prev + 1 never overflows. *)
fn one_contour(
    f: !Font,
    prev: I32,
    b: I32,
    np: PointCount,
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    if prev < arith_neg(1) then
        ()
    else if b <= prev then
        ()
    else if b >= np then
        ()
    else
        draw_contour(f, arith_add(prev, 1), b, minx, maxy, sc)

(* The end of the contour before contour ci: ~1 before the first. *)
fn contour_prev{ci:nat | ci < CONTOUR_CAP}(f: !Font, ci: int(ci)):<> I32 =
    if ci = 0 then
        arith_neg(1)
    else
        end_get(f, arith_sub(ci, 1))

fun contours_walk{k,ci:nat | ci + k <= CONTOUR_CAP} .<k>. (
    left: int(k),
    f: !Font,
    ci: int(ci),
    np: PointCount,
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    if left = 0 then
        ()
    else let
        val () = one_contour(f, contour_prev(f, ci), end_get(f, ci), np, minx, maxy, sc)
    in
        contours_walk(arith_sub(left, 1), f, arith_add(ci, 1), np, minx, maxy, sc)
    end

implement contours(f, nends, minx, maxy, sc) =
    contours_walk(nends, f, 0, font_get_point_count(f), minx, maxy, sc)

fn dpix_x(x: int, minx: double, sc: double):<1> double = (n_i2d(x) - minx) * sc + 8.0

fn dpix_y(y: int, maxy: double, sc: double):<1> double = (maxy - n_i2d(y)) * sc + 8.0

fn dabs(v: double):<> double = if v < 0.0 then ~v else v

fn cubic_flat(
    x0: double,
    y0: double,
    x1: double,
    y1: double,
    x2: double,
    y2: double,
    x3: double,
    y3: double
):<> bool = let
    val e1x = dabs(3.0 * x1 - 2.0 * x0 - x3)
    val e1y = dabs(3.0 * y1 - 2.0 * y0 - y3)
    val e2x = dabs(3.0 * x2 - x0 - 2.0 * x3)
    val e2y = dabs(3.0 * y2 - y0 - 2.0 * y3)
in
    e1x + e1y + e2x + e2y <= 6.0
end

fun cubic_subdiv{d:nat} .<d>. (
    depth: int(d),
    f: !Font,
    x0: double,
    y0: double,
    x1: double,
    y1: double,
    x2: double,
    y2: double,
    x3: double,
    y3: double
):<1> void =
    if depth = 0 then
        edge_push(f, iround(x0), iround(y0), iround(x3), iround(y3))
    else if cubic_flat(x0, y0, x1, y1, x2, y2, x3, y3) then
        edge_push(f, iround(x0), iround(y0), iround(x3), iround(y3))
    else let
        val x01 = (x0 + x1) * 0.5
        and y01 = (y0 + y1) * 0.5
        val x12 = (x1 + x2) * 0.5
        and y12 = (y1 + y2) * 0.5
        val x23 = (x2 + x3) * 0.5
        and y23 = (y2 + y3) * 0.5
        val x012 = (x01 + x12) * 0.5
        and y012 = (y01 + y12) * 0.5
        val x123 = (x12 + x23) * 0.5
        and y123 = (y12 + y23) * 0.5
        val xm = (x012 + x123) * 0.5
        and ym = (y012 + y123) * 0.5
        val () = cubic_subdiv(arith_sub(depth, 1), f, x0, y0, x01, y01, x012, y012, xm, ym)
    in
        cubic_subdiv(arith_sub(depth, 1), f, xm, ym, x123, y123, x23, y23, x3, y3)
    end

fn cff_emit_cubic{i:nat | i + 3 < POINT_CAP}(
    f: !Font,
    i: int(i),
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    cubic_subdiv(
        6,
        f,
        dpix_x(pt_x(f, i), minx, sc),
        dpix_y(pt_y(f, i), maxy, sc),
        dpix_x(pt_x(f, arith_add(i, 1)), minx, sc),
        dpix_y(pt_y(f, arith_add(i, 1)), maxy, sc),
        dpix_x(pt_x(f, arith_add(i, 2)), minx, sc),
        dpix_y(pt_y(f, arith_add(i, 2)), maxy, sc),
        dpix_x(pt_x(f, arith_add(i, 3)), minx, sc),
        dpix_y(pt_y(f, arith_add(i, 3)), maxy, sc)
    )

fn cff_close_xy{a,b:nat | a < POINT_CAP; b < POINT_CAP}(
    f: !Font,
    a: int(a),
    b: int(b),
    minx: double,
    maxy: double,
    sc: double
):<1> void = emit_xy(f, pt_x(f, b), pt_y(f, b), pt_x(f, a), pt_y(f, a), minx, maxy, sc)

(* The contour is the points a..b of the decoded table; rem counts the points still to visit. *)
fun cff_walk_pts{n,a,b,i:nat | a <= b; b < 3200; i <= b} .<n>. (
    rem: int(n),
    f: !Font,
    a: int(a),
    b: int(b),
    i: int(i),
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    if rem = 0 then
        cff_close_xy(f, a, b, minx, maxy, sc)
    else if i >= b then
        cff_close_xy(f, a, b, minx, maxy, sc)
    else let
        val next = arith_add(i, 1)
        val kind = pt_on(f, next)
    in
        if kind = 1 then let
            val () =
                emit_xy(f, pt_x(f, i), pt_y(f, i), pt_x(f, next), pt_y(f, next), minx, maxy, sc)
        in
            cff_walk_pts(arith_sub(rem, 1), f, a, b, next, minx, maxy, sc)
        end else if not(kind = 2) then
            cff_close_xy(f, a, b, minx, maxy, sc)
        else if arith_add(i, 3) <= b then let
            val () = cff_emit_cubic(f, i, minx, maxy, sc)
        in
            cff_walk_pts(arith_sub(rem, 1), f, a, b, arith_add(i, 3), minx, maxy, sc)
        end else
            cff_close_xy(f, a, b, minx, maxy, sc)
    end

(* CFF contour ends are written by close_contour below the point count; one check per
   contour that it is a run of at least two points inside it (prev is the end of the contour
   before it, ~1 for the first; prev < b is tested first, so prev + 1 never overflows). *)
fn cff_one_contour(
    f: !Font,
    prev: I32,
    b: I32,
    np: PointCount,
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    if prev < arith_neg(1) then
        ()
    else if b <= prev then
        ()
    else if b <= arith_add(prev, 1) then
        ()
    else if b >= np then
        ()
    else
        cff_walk_pts(
            arith_sub(b, prev),
            f,
            arith_add(prev, 1),
            b,
            arith_add(prev, 1),
            minx,
            maxy,
            sc
        )

fun cff_contours_loop{n,ci:nat | ci + n <= CONTOUR_CAP} .<n>. (
    rem: int(n),
    f: !Font,
    ci: int(ci),
    np: PointCount,
    minx: double,
    maxy: double,
    sc: double
):<1> void =
    if rem = 0 then
        ()
    else let
        val () = cff_one_contour(f, contour_prev(f, ci), end_get(f, ci), np, minx, maxy, sc)
    in
        cff_contours_loop(arith_sub(rem, 1), f, arith_add(ci, 1), np, minx, maxy, sc)
    end

implement cff_contours(f, nends, minx, maxy, sc) =
    cff_contours_loop(nends, f, 0, font_get_point_count(f), minx, maxy, sc)

fun bbox_walk{k,i:nat | i + k <= POINT_LIMIT} .<k>. (
    left: int(k),
    f: !Font,
    i: int(i),
    minx: &int,
    miny: &int,
    maxx: &int,
    maxy: &int
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val x = pt_x(f, i)
        val y = pt_y(f, i)
        val () = if x < minx then minx := x else ()
        val () = if y < miny then miny := y else ()
        val () = if x > maxx then maxx := x else ()
        val () = if y > maxy then maxy := y else ()
    in
        bbox_walk(arith_sub(left, 1), f, arith_add(i, 1), minx, miny, maxx, maxy)
    end

(* The bounding box of points 1 .. n-1 (point 0 seeds it). *)
implement bbox(f, n, minx, miny, maxx, maxy) =
    if n <= 1 then
        ()
    else
        bbox_walk(arith_sub(n, 1), f, 1, minx, miny, maxx, maxy)
