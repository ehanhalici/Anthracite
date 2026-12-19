#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* Synthetic emboldening of a decoded outline (both outline kinds share the point tables). *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_math.sats"
staload "data_font/private/font_metrics.sats"
staload "data_font/raster/private/font_embolden.sats"

(* The decoded points are 0 .. np-1 (np <= POINT_LIMIT = 3200). Their original places are kept at
   EMBOLDEN_SCRATCH + i while the grown ones are written back over them: the copy ends below 6400,
   inside the 8192-word tables, and the outline expansion of the TrueType scan (3200 .. 6699) only
   runs after the emboldening is done. *)
#define EMBOLDEN_SCRATCH 3200

(* A turn sharper than about 160 degrees (cosine of the angle between the two edges at or below
   -15/16) is not mitred: its miter would shoot far past the stroke, as in FreeType. *)
#define BOLD_SHARP_COS ~0.9375

implement bold_strength_px(px) = let
    val s = n_i2d(px) / 24.0
in
    if s < 0.5 then
        0.5
    else if s > 3.0 then
        3.0
    else
        s
end

(* Which side of its travel the ink of a contour lies on: on the left for a counter-clockwise
   outer contour (PostScript, CFF), on the right for a clockwise one (TrueType). *)
datatype InkSide =
      InkLeft
    | InkRight

(* The half stroke in font units, horizontally and vertically, and the side of the ink. *)
typedef Grow = @{
    hx = double,
    hy = double,
    side = InkSide
}

(* ---- the original places ---- *)
fun scratch_copy{k,i:nat | i + k <= POINT_LIMIT} .<k>. (
    left: int(k),
    f: !Font,
    i: int(i)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = pt_set(f, EMBOLDEN_SCRATCH + i, pt_x(f, i), pt_y(f, i), pt_on(f, i))
    in
        scratch_copy(left - 1, f, i + 1)
    end

fn ox{i:nat | i < POINT_LIMIT}(f: !Font, i: int(i)):<1> double =
    n_i2d(pt_x(f, EMBOLDEN_SCRATCH + i))

fn oy{i:nat | i < POINT_LIMIT}(f: !Font, i: int(i)):<1> double =
    n_i2d(pt_y(f, EMBOLDEN_SCRATCH + i))

fn same_place{i,j:nat | i < POINT_LIMIT; j < POINT_LIMIT}(f: !Font, i: int(i), j: int(j)):<1> bool =
    pt_x(f, EMBOLDEN_SCRATCH + i) = pt_x(f, EMBOLDEN_SCRATCH + j)
        andalso pt_y(f, EMBOLDEN_SCRATCH + i) = pt_y(f, EMBOLDEN_SCRATCH + j)

(* ---- the contours ---- *)

(* A contour as the points a .. a+c-1 of the decoded table; c = 0 for one that is not drawn. *)
typedef ContourSpan = [a,c:nat | a + c <= POINT_LIMIT] @{
    a = int(a),
    c = int(c)
}

(* The end of the contour before contour ci: ~1 before the first. *)
fn end_before{ci:nat | ci < CONTOUR_CAP}(f: !Font, ci: int(ci)):<1> I32 =
    if ci = 0 then ~1 else end_get(f, ci - 1)

(* The contour ends were read back from the word table: the same check as the scan's, that the
   contour is a non-empty run prev+1 .. b inside the np decoded points; one that is not is left out. *)
fn contour_span{ci:nat | ci < CONTOUR_CAP}(
    f: !Font,
    ci: int(ci),
    np: PointCount
):<1> ContourSpan = let
    val prev = end_before(f, ci)
    val b = end_get(f, ci)
in
    if prev < ~1 then
        @{a = 0, c = 0}
    else if b <= prev then
        @{a = 0, c = 0}
    else if b >= np then
        @{a = 0, c = 0}
    else
        @{a = prev + 1, c = b - prev}
end

(* ---- orientation ---- *)

(* Twice the signed area of the contour's control polygon (shoelace), from point k on. *)
fun contour_area{l,k,c,a:nat | k + l == c; a + c <= POINT_LIMIT; c >= 1} .<l>. (
    left: int(l),
    f: !Font,
    a: int(a),
    c: int(c),
    k: int(k),
    acc: double
):<1> double =
    if left = 0 then
        acc
    else let
        val i = a + k
        val j = a + font_mod(k + 1, c)
        val cross = ox(f, i) * oy(f, j) - ox(f, j) * oy(f, i)
    in
        contour_area(left - 1, f, a, c, k + 1, acc + cross)
    end

fn span_area(f: !Font, s: ContourSpan):<1> double =
    if s.c > 0 then
        contour_area(s.c, f, s.a, s.c, 0, 0.0)
    else
        0.0

fun outline_area{k,ci:nat | ci + k <= CONTOUR_CAP} .<k>. (
    left: int(k),
    f: !Font,
    ci: int(ci),
    np: PointCount,
    acc: double
):<1> double =
    if left = 0 then
        acc
    else
        outline_area(left - 1, f, ci + 1, np, acc + span_area(f, contour_span(f, ci, np)))

(* ---- the offset of one point ---- *)

(* The square root of s in 1 .. 2: five Newton steps from 1.5 reach the double nearest the root
   (the error squares each step: 0.09, 3e-3, 2e-6, 2e-12, below 1e-23). *)
fn newton(s: double, x: double):<> double = (x + s / x) * 0.5

fn root_1_2(s: double):<> double = newton(s, newton(s, newton(s, newton(s, newton(s, 1.5)))))

fn dmag(v: double):<> double = if v < 0.0 then ~v else v

(* The length of (dx, dy): the larger magnitude m times the root of (dx/m)^2 + (dy/m)^2, a sum in
   1 .. 2. *)
fn vlen(dx: double, dy: double):<> double = let
    val m = (if dmag(dx) > dmag(dy) then dmag(dx) else dmag(dy)): double
in
    if m > 0.0 then let
        val a = dx / m
        and b = dy / m
    in
        m * root_1_2(a * a + b * b)
    end else
        0.0
end

typedef Shift = @{
    x = double,
    y = double
}

(* One component of the miter: the sum of the two unit normals scaled to the half stroke h over
   1 + cos (the point at distance h from both shifted edges), unless the shorter edge l would be
   overrun at a convex corner, where the shift is held to l over the sine of the turn (FreeType's
   restriction for collapsing segments). *)
fn miter_part(raw: double, h: double, q: double, l: double, d1: double):<> double =
    if h * q <= l * d1 then
        raw * h / d1
    else
        raw * l / q

(* The shift of a point whose incoming edge is (ix, iy) long li and outgoing edge (vx, vy) long lo
   (unit vectors). *)
fn miter(
    g: Grow,
    ix: double,
    iy: double,
    li: double,
    vx: double,
    vy: double,
    lo: double
):<> Shift = let
    val d = ix * vx + iy * vy
    val l = (if li < lo then li else lo): double
    val turn = vx * iy - vy * ix
in
    if d <= BOLD_SHARP_COS then
        @{x = 0.0, y = 0.0}
    else
        case+ g.side of
        | InkLeft() => @{
                x = miter_part(iy + vy, g.hx, turn, l, 1.0 + d),
                y = miter_part(~(ix + vx), g.hy, turn, l, 1.0 + d)
            }
        | InkRight() => @{
                x = miter_part(~(iy + vy), g.hx, ~turn, l, 1.0 + d),
                y = miter_part(ix + vx, g.hy, ~turn, l, 1.0 + d)
            }
end

(* The shift of the point P between its neighbours A (before) and B (after): none when either edge
   has no length (every point of the contour at one place). *)
fn corner_shift(
    g: Grow,
    ax: double,
    ay: double,
    px: double,
    py: double,
    bx: double,
    by: double
):<> Shift = let
    val li = vlen(px - ax, py - ay)
    and lo = vlen(bx - px, by - py)
in
    if li > 0.0 andalso lo > 0.0 then
        miter(g, (px - ax) / li, (py - ay) / li, li, (bx - px) / lo, (by - py) / lo, lo)
    else
        @{x = 0.0, y = 0.0}
end

(* ---- the neighbours ---- *)

(* Which way along the contour a neighbour is looked for. *)
datatype Way =
      WayBack
    | WayOn

(* The point s steps from k along the contour of c points, cyclically. *)
fun step_from{k,s,c:nat | k < c; s < c; c > 0; c <= POINT_LIMIT}(
    way: Way,
    k: int(k),
    s: int(s),
    c: int(c)
):<1> [j:nat | j < c] int(j) =
    case+ way of
    | WayBack() => font_mod(k + c - s, c)
    | WayOn() => font_mod(k + s, c)

(* The nearest point of the contour, going way from k, that is not at the place of point k
   (coincident points, such as a closing point repeated on the start, are passed over); k itself when
   every point of the contour is there. s counts the steps taken, left the ones still allowed. *)
fun apart{l,s,k,c,a:nat | s + l == c; s >= 1; k < c; a + c <= POINT_LIMIT} .<l>. (
    left: int(l),
    f: !Font,
    way: Way,
    a: int(a),
    c: int(c),
    k: int(k),
    s: int(s)
):<1> [j:nat | j < c] int(j) =
    if left = 0 then
        k
    else let
        val j = step_from(way, k, s, c)
    in
        if same_place(f, a + j, a + k) then
            apart(left - 1, f, way, a, c, k, s + 1)
        else
            j
    end

(* ---- growing ---- *)

(* Point k of the contour a .. a+c-1 is written at its grown place, its flag kept. *)
fn grow_point{k,c,a:nat | k < c; a + c <= POINT_LIMIT; c >= 2}(
    f: !Font,
    g: Grow,
    a: int(a),
    c: int(c),
    k: int(k)
):<1> void = let
    val i = a + k
    val before = a + apart(c - 1, f, WayBack(), a, c, k, 1)
    and after = a + apart(c - 1, f, WayOn(), a, c, k, 1)
    val px = ox(f, i)
    and py = oy(f, i)
    val shift = corner_shift(g, ox(f, before), oy(f, before), px, py, ox(f, after), oy(f, after))
in
    pt_set(f, i, iround(px + shift.x), iround(py + shift.y), pt_on(f, EMBOLDEN_SCRATCH + i))
end

fun grow_contour{l,k,c,a:nat | k + l == c; a + c <= POINT_LIMIT; c >= 2} .<l>. (
    left: int(l),
    f: !Font,
    g: Grow,
    a: int(a),
    c: int(c),
    k: int(k)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = grow_point(f, g, a, c, k)
    in
        grow_contour(left - 1, f, g, a, c, k + 1)
    end

(* A contour of one point has no edge to grow from: it stays. *)
fn grow_span(f: !Font, g: Grow, s: ContourSpan):<1> void =
    if s.c >= 2 then
        grow_contour(s.c, f, g, s.a, s.c, 0)
    else
        ()

fun grow_outline{k,ci:nat | ci + k <= CONTOUR_CAP} .<k>. (
    left: int(k),
    f: !Font,
    g: Grow,
    ci: int(ci),
    np: PointCount
):<1> void =
    if left = 0 then
        ()
    else let
        val () = grow_span(f, g, contour_span(f, ci, np))
    in
        grow_outline(left - 1, f, g, ci + 1, np)
    end

(* ---- orchestration ---- *)

(* Half the stroke of the current size in font units (pixels over the scale); 0 without a scale. *)
fn half_stroke_units(f: !Font):<1> double = let
    val sc = scale_of(f)
in
    if sc > 0.0 then
        bold_strength_px(font_get_px(f)) / sc * 0.5
    else
        0.0
end

fn grow_sided(f: !Font, half: double, side: InkSide, np: PointCount):<1> void =
    grow_outline(font_get_contour_count(f), f, @{hx = half, hy = half, side = side}, 0, np)

implement outline_embolden(f) = let
    val np = font_get_point_count(f)
    val half = half_stroke_units(f)
in
    if np <= 0 then
        ()
    else if half <= 0.0 then
        ()
    else let
        val () = scratch_copy(np, f, 0)
        val area = outline_area(font_get_contour_count(f), f, 0, np, 0.0)
    in
        if area > 0.0 then
            grow_sided(f, half, InkLeft(), np)
        else if area < 0.0 then
            grow_sided(f, half, InkRight(), np)
        else
            ()
    end
end
