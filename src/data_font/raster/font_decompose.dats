#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "airlock.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"

(* An outline's pixel box and contours for the grey rasterizer (font_decompose.sats). *)
staload "data_font/raster/font_fixed.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/raster/font_decompose.sats"

#define OUTLINE_POINTS_VALUE 8192
#define OUTLINE_CONTOURS_VALUE 512

implement outline_axis_make() = mem_array_make_elt<OutlineCoord>(i2sz(OUTLINE_POINTS_VALUE), 0)

implement outline_axis_free(axis) = mem_array_free<OutlineCoord>(axis, i2sz(OUTLINE_POINTS_VALUE))

implement outline_ends_make() = mem_array_make_elt<ContourEnd>(i2sz(OUTLINE_CONTOURS_VALUE), 0)

implement outline_ends_free(ends) = mem_array_free<ContourEnd>(ends, i2sz(OUTLINE_CONTOURS_VALUE))

(* ---- the pixel box ---- *)

(* An outline coordinate of point i, held to 512 pixels (outline26_of). *)
fn coord_at{i:nat | i < OUTLINE_POINTS}(b: !OutlineAxis, i: int(i)):<> Outline26 =
    outline26_of(arrayptr_get_at<OutlineCoord>(b, i2sz(i)))

fn lower{a,b:int | ~OUTLINE_26_MAX <= a; ~OUTLINE_26_MAX <= b}(
    a: int(a),
    b: int(b)
):<> [m:int | ~OUTLINE_26_MAX <= m; m <= a; m <= b] int(m) = if a < b then a else b

fn upper{a,b:int | a <= OUTLINE_26_MAX; b <= OUTLINE_26_MAX}(
    a: int(a),
    b: int(b)
):<> [m:int | a <= m; b <= m; m <= OUTLINE_26_MAX] int(m) = if a > b then a else b

(* A box side of hi - lo pixels (0 .. 1026), held to GRAY_SIDE_MAX (clamp: see PixelBox). *)
fn box_side{v:int | 0 <= v; v <= 1026}(v: int(v)):<> [s:nat | s <= GRAY_SIDE_MAX] int(s) =
    if v > 254 then 254 else v

(* ft_glyphslot_preset_bitmap, FT_RENDER_MODE_NORMAL: the floor of the minimum and the ceiling
   of the maximum on each axis. *)
fn box_of
    {a,b,c,d:int |
        ~OUTLINE_26_MAX <= a;
        a <= b;
        b <= OUTLINE_26_MAX;
        ~OUTLINE_26_MAX <= c;
        c <= d;
        d <= OUTLINE_26_MAX
    }
(xmin: int(a), xmax: int(b), ymin: int(c), ymax: int(d)):<> PixelBox = let
    val left = ft_pix_floor(xmin)
    val right = ft_pix_ceil(xmax)
    val bottom = ft_pix_floor(ymin)
    val top = ft_pix_ceil(ymax)
in
    @{left = left, top = top, w = box_side(right - left), h = box_side(top - bottom)}
end

(* FT_Outline_Get_CBox: the extent of every point from i on, control points included. *)
fun box_from
    {i,np:nat | i <= np; np <= OUTLINE_POINTS}
    {a,b,c,d:int |
        ~OUTLINE_26_MAX <= a;
        a <= b;
        b <= OUTLINE_26_MAX;
        ~OUTLINE_26_MAX <= c;
        c <= d;
        d <= OUTLINE_26_MAX
    }
    .<np-i>.
(
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    i: int(i),
    npts: int(np),
    xmin: int(a),
    xmax: int(b),
    ymin: int(c),
    ymax: int(d)
):<> PixelBox =
    if i >= npts then
        box_of(xmin, xmax, ymin, ymax)
    else let
        val x = coord_at(xs, i)
        val y = coord_at(ys, i)
    in
        box_from(
            xs,
            ys,
            i + 1,
            npts,
            lower(x, xmin),
            upper(x, xmax),
            lower(y, ymin),
            upper(y, ymax)
        )
    end

implement outline_pixel_box(xs, ys, npts) =
    if npts = 0 then
        @{left = 0, top = 0, w = 0, h = 0}
    else let
        val x = coord_at(xs, 0)
        val y = coord_at(ys, 0)
    in
        box_from(xs, ys, 1, npts, x, x, y, y)
    end

implement box_origin_x(b) = ~64 * b.left

implement box_origin_y(b) = 64 * (b.h - b.top)

(* ---- FT_Outline_Decompose ---- *)

typedef Vec = @{
    x = Gray26,
    y = Gray26
}

(* Point i translated onto the box. *)
fn point_at{i:nat | i < OUTLINE_POINTS}(
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    ox: GrayOrigin,
    oy: GrayOrigin,
    i: int(i)
):<> Vec = @{x = coord_at(xs, i) + ox, y = coord_at(ys, i) + oy}

(* The middle of two translated coordinates as C divides their sum: toward zero. *)
fn middle_of{a,b:int | ~GRAY_26_MAX <= a; a <= GRAY_26_MAX; ~GRAY_26_MAX <= b; b <= GRAY_26_MAX}(
    a: int(a),
    b: int(b)
):<> Gray26 =
    if a + b >= 0 then let
        prval () = quotient_mul_le{a + b}{2}()
    in
        arith_ndiv(a + b, 2)
    end else let
        prval () = quotient_mul_le{~(a + b)}{2}()
    in
        ~arith_ndiv(~(a + b), 2)
    end

fn middle(a: Vec, b: Vec):<> Vec = @{x = middle_of(a.x, b.x), y = middle_of(a.y, b.y)}

(* FT_CURVE_TAG: the two low bits of a point's tag. *)
datatype CurveTag =
      TagOn
    | TagConic
    | TagCubic

fn tag_at{i:nat | i < 8192}(tags: !BufN(8192), i: int(i)):<> CurveTag = let
    val v = bufn_get(tags, i)
    val low = v - 4 * quotient(v, 4)
in
    if low = 1 then
        TagOn()
    else if low = 0 then
        TagConic()
    else
        TagCubic()
end

(* A contour closed by a cubic arc back to its start (Close): drawn unless the arc was cut. *)
fn closed_by(a: GrayArc):<> Decomposed =
    case+ a of
    | ArcDrawn() => DecomposeDrawn()
    | ArcCut() => DecomposeInvalid()

(* The rest of one contour (the while loop): the points after point up to limit, then the line
   that closes the contour back to start. Each step reads the point after the current one. *)
fun contour_rest{p,lim:int | ~1 <= p; p <= lim; lim < OUTLINE_POINTS} .<lim-p>. (
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ox: GrayOrigin,
    oy: GrayOrigin,
    point: int(p),
    limit: int(lim),
    start: Vec
):<!wrt> Decomposed =
    if point >= limit then let
        (* close the contour with a line segment *)
        val () = gray_line_to(cells, st, start.x, start.y)
    in
        DecomposeDrawn()
    end else let
        val q = point + 1
    in
        case+ tag_at(tags, q) of
        | TagOn() => let
                val v = point_at(xs, ys, ox, oy, q)
                val () = gray_line_to(cells, st, v.x, v.y)
            in
                contour_rest(cells, arcs, st, xs, ys, tags, ox, oy, q, limit, start)
            end
        | TagConic() => conic_rest(
                cells,
                arcs,
                st,
                xs,
                ys,
                tags,
                ox,
                oy,
                q,
                limit,
                start,
                point_at(xs, ys, ox, oy, q)
            )
        | TagCubic() =>
            if q >= limit then
                DecomposeInvalid()
            else (
                case+ tag_at(tags, q + 1) of
                | TagCubic() => let
                        val c1 = point_at(xs, ys, ox, oy, q)
                        val c2 = point_at(xs, ys, ox, oy, q + 1)
                    in
                        if q + 2 <= limit then let
                            val v = point_at(xs, ys, ox, oy, q + 2)
                        in
                            case+ gray_cubic_to(
                                cells,
                                arcs,
                                st,
                                c1.x,
                                c1.y,
                                c2.x,
                                c2.y,
                                v.x,
                                v.y
                            ) of
                            | ArcDrawn() => contour_rest(
                                    cells,
                                    arcs,
                                    st,
                                    xs,
                                    ys,
                                    tags,
                                    ox,
                                    oy,
                                    q + 2,
                                    limit,
                                    start
                                )
                            | ArcCut() => DecomposeInvalid()
                        end else
                            closed_by(gray_cubic_to(
                                cells,
                                arcs,
                                st,
                                c1.x,
                                c1.y,
                                c2.x,
                                c2.y,
                                start.x,
                                start.y
                            ))
                    end
                | TagOn() => DecomposeInvalid()
                | TagConic() => DecomposeInvalid()
            )
    end

(* Conic arcs from the control point at point (Do_Conic): an on point ends the arc, a second
   control point makes the middle of the two an implied on point, the contour's end closes the
   arc back to start. *)
and conic_rest{p,lim:int | 0 <= p; p <= lim; lim < OUTLINE_POINTS} .<lim-p>. (
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ox: GrayOrigin,
    oy: GrayOrigin,
    point: int(p),
    limit: int(lim),
    start: Vec,
    control: Vec
):<!wrt> Decomposed =
    if point >= limit then let
        val () = gray_conic_to(cells, st, control.x, control.y, start.x, start.y)
    in
        DecomposeDrawn()
    end else let
        val q = point + 1
        val v = point_at(xs, ys, ox, oy, q)
    in
        case+ tag_at(tags, q) of
        | TagOn() => let
                val () = gray_conic_to(cells, st, control.x, control.y, v.x, v.y)
            in
                contour_rest(cells, arcs, st, xs, ys, tags, ox, oy, q, limit, start)
            end
        | TagConic() => let
                val m = middle(control, v)
                val () = gray_conic_to(cells, st, control.x, control.y, m.x, m.y)
            in
                conic_rest(cells, arcs, st, xs, ys, tags, ox, oy, q, limit, start, v)
            end
        | TagCubic() => DecomposeInvalid()
    end

(* A contour whose first and last points are both off the curve starts at their middle. *)
fn contour_from_middle{first,last:nat | first <= last; last < OUTLINE_POINTS}(
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ox: GrayOrigin,
    oy: GrayOrigin,
    first: int(first),
    last: int(last)
):<!wrt> Decomposed = let
    val start = middle(point_at(xs, ys, ox, oy, first), point_at(xs, ys, ox, oy, last))
    val () = gray_move_to(st, start.x, start.y)
in
    contour_rest(cells, arcs, st, xs, ys, tags, ox, oy, first - 1, last, start)
end

(* One contour, first .. last: its start (the first point, or for a first conic control point the
   last point if it is on the curve, else the middle of the two), a move there, then the rest. *)
fn contour{first,last:nat | first <= last; last < OUTLINE_POINTS}(
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ox: GrayOrigin,
    oy: GrayOrigin,
    first: int(first),
    last: int(last)
):<!wrt> Decomposed =
    case+ tag_at(tags, first) of
    | TagCubic() => DecomposeInvalid()
    | TagOn() => let
            val start = point_at(xs, ys, ox, oy, first)
            val () = gray_move_to(st, start.x, start.y)
        in
            contour_rest(cells, arcs, st, xs, ys, tags, ox, oy, first, last, start)
        end
    | TagConic() => (
            case+ tag_at(tags, last) of
            | TagOn() => let
                    val start = point_at(xs, ys, ox, oy, last)
                    val () = gray_move_to(st, start.x, start.y)
                in
                    contour_rest(cells, arcs, st, xs, ys, tags, ox, oy, first - 1, last - 1, start)
                end
            | TagConic() => contour_from_middle(cells, arcs, st, xs, ys, tags, ox, oy, first, last)
            | TagCubic() => contour_from_middle(cells, arcs, st, xs, ys, tags, ox, oy, first, last)
        )

(* The contours from c on; prev is the last point of the contour before (-1 for the first). *)
fun contours_from
    {np:nat | np <= OUTLINE_POINTS}
    {nc:nat | nc <= OUTLINE_CONTOURS}
    {c:nat | c <= nc}
    {prev:int | ~1 <= prev; prev < np}
    .<nc-c>.
(
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds,
    npts: int(np),
    ncont: int(nc),
    ox: GrayOrigin,
    oy: GrayOrigin,
    c: int(c),
    prev: int(prev)
):<!wrt> Decomposed =
    if c >= ncont then
        DecomposeDrawn()
    else let
        val first = prev + 1
        val last = arrayptr_get_at<ContourEnd>(ends, i2sz(c))
    in
        if last < first then
            DecomposeInvalid()
        else if last >= npts then
            DecomposeInvalid()
        else (
            case+ contour(cells, arcs, st, xs, ys, tags, ox, oy, first, last) of
            | DecomposeDrawn() =>
                contours_from(cells, arcs, st, xs, ys, tags, ends, npts, ncont, ox, oy, c + 1, last)
            | DecomposeInvalid() => DecomposeInvalid()
        )
    end

implement outline_decompose(cells, arcs, st, xs, ys, tags, ends, npts, ncont, ox, oy) =
    contours_from(cells, arcs, st, xs, ys, tags, ends, npts, ncont, ox, oy, 0, ~1)
