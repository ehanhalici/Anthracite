#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"
#include "mem_array.hats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"

(* FreeType's grey coverage rasterizer (font_gray.sats); line numbers refer to
   freetype-2.14.3/src/smooth/ftgrays.c. *)
staload "data_font/raster/font_fixed.sats"
staload "data_font/raster/font_gray.sats"

#define GRAY_CELLS_VALUE 65024
#define GRAY_ARCS_VALUE 49
#define GRAY_COVER_MAX_VALUE 1073741824
#define GRAY_AREA_MAX_VALUE 2305843009213693952LL
(* 0xFFFFFFFF, the dividend of FT_UDIVPREP. *)
#define UDIV_ONE 4294967295LL
#define UDIV_ONE_STATIC 4294967295

(* ---- the cell table ---- *)

implement outline26_of(v) =
    (* clamp: see outline26_of in font_gray.sats *)
    if v > 32768 then 32768 else if v < ~32768 then ~32768 else v

(* clamp: MulFix(l + a) - MulFix(l) for an advance a of 0 .. 65535 units is 0 .. MulFix(a) + 1, at
   most 402655233 *)
implement advance26_of(v) =
    if v < 0LL then
        0
    else if v > 1073740800LL then
        1073740800
    else
        int_of_llint(v)

implement outline26_wide(v) =
    (* clamp: see outline26_of in font_gray.sats *)
    if v > 32768LL then
        32768
    else if v < g1int2int_int_llint(~32768) then
        ~32768
    else
        int_of_llint(v)

implement outline26_scaled(v, scale) =
    outline26_wide(ft_mulfix{2147483648,FT_SCALE_MAX,13194407968768}(g1int2int_int_llint(v), scale))

implement outline26_sum(a, d) = outline26_wide(g1int2int_int_llint(a) + g1int2int_int_llint(d))

implement gray_cells_make() = let
    val zero: GrayCell = @{cover = 0, area = 0LL}
in
    mem_array_make_elt<GrayCell>(i2sz(GRAY_CELLS_VALUE), zero)
end

implement gray_cells_free(cells) = mem_array_free<GrayCell>(cells, i2sz(GRAY_CELLS_VALUE))

implement gray_arcs_make() = let
    val origin: GrayPoint = @{x = 0, y = 0}
in
    mem_array_make_elt<GrayPoint>(i2sz(GRAY_ARCS_VALUE), origin)
end

implement gray_arcs_free(arcs) = mem_array_free<GrayPoint>(arcs, i2sz(GRAY_ARCS_VALUE))

implement gray_start(w, h) = @{w = w, h = h, x = 0, y = 0, cell = ~1}

(* A change of cover in one cell crossing (fy2 - fy1, both 0 .. 256) and the horizontal sum the
   area multiplies it by (fx1 + fx2, both 0 .. 256). *)
typedef CoverStep = [v:int | ~256 <= v; v <= 256] int(v)
typedef AreaWidth = [v:int | 0 <= v; v <= 512] int(v)

(* A cover past 2^30 or an area past 2^61 stays there (clamp: a crossing adds at most 256 to a
   cover and 2^17 to an area, and no glyph crosses one cell 2^22 times). *)
fn cover_add(c: GrayCover, a: CoverStep):<> GrayCover = let
    val s = c + a
in
    if s > GRAY_COVER_MAX_VALUE then
        GRAY_COVER_MAX_VALUE
    else if s < ~GRAY_COVER_MAX_VALUE then
        ~GRAY_COVER_MAX_VALUE
    else
        s
end

fn area_add{d:int | ~131072 <= d; d <= 131072}(c: GrayArea, d: llint(d)):<> GrayArea = let
    val s = c + d
in
    if s > GRAY_AREA_MAX_VALUE then
        GRAY_AREA_MAX_VALUE
    else if s < 0LL - GRAY_AREA_MAX_VALUE then
        0LL - GRAY_AREA_MAX_VALUE
    else
        s
end

(* FT_INTEGRATE (526): the cover a and the area a * b added to the current cell; the null cell
   takes nothing. *)
fn integrate(cells: !GrayCells, cell: GrayCellIx, a: CoverStep, b: AreaWidth):<!wrt> void =
    if cell < 0 then
        ()
    else let
        val old = arrayptr_get_at<GrayCell>(cells, cell)
        val (pf | ab) = arith_mul_bounded{256,512}(a, b)
        val sum: GrayCell = @{
            cover = cover_add(old.cover, a),
            area = area_add(old.area, g1int2int_int_llint(ab))
        }
    in
        arrayptr_set_at<GrayCell>(cells, cell, sum)
    end

(* gray_set_cell (571): a row outside the box or a column right of it is the null cell; a column
   left of it is the cell left of the box (min_ex - 1). *)
fn set_cell{ex,ey:int | ~1073741824 <= ex; ex <= 1073741824; ~1073741824 <= ey; ey <= 1073741824}(
    st: &GrayState >> _,
    ex: int(ex),
    ey: int(ey)
):<!wrt> void =
    if ey < 0 then
        st.cell := ~1
    else if ey >= st.h then
        st.cell := ~1
    else if ex >= st.w then
        st.cell := ~1
    else if ex < 0 then
        st.cell := ey * 256
    else
        st.cell := ey * 256 + ex + 1

(* TRUNC (333) and FRACT (335) of a subpixel coordinate: its pixel and its place in it. *)
typedef GrayPix = [v:int | ~2048 <= v; v <= 2048] int(v)
typedef Frac = [v:int | 0 <= v; v <= 256] int(v)

fn trunc_of{x:int | ~524288 <= x; x <= 524288}(
    x: int(x)
):<> [p:int | 256 * p <= x; x < 256 * p + 256] int(p) = ft_floor_div(x, 256)

fn fract_of{x:int | ~524288 <= x; x <= 524288}(x: int(x)):<> [f:nat | f < 256] int(f) =
    x - 256 * trunc_of(x)

(* UPSCALE (338): a 26.6 coordinate in subpixels. *)
fn upscale(v: Gray26):<> GrayPos = 4 * v

(* ---- FT_UDIV (396) ---- *)

(* FT_UDIVPREP: 0xFFFFFFFF / |d| (0 when the line stays in one cell coordinate e1 = e2), its product with d within
   +-0xFFFFFFFF. (FreeType keeps the signed quotient and negates it where it divides by -d.) *)
typedef Recip(d:int) =
    [r:nat | r <= UDIV_ONE_STATIC; ~UDIV_ONE_STATIC <= r * d; r * d <= UDIV_ONE_STATIC] llint(r)

fn recip_magnitude{m:int | 1 <= m; m <= 1048576}(
    m: int(m)
):<> [r:nat | r <= UDIV_ONE_STATIC; m * r <= UDIV_ONE_STATIC] llint(r) = let
    prval () = quotient_le{UDIV_ONE_STATIC,m}()
    prval () = quotient_mul_le{UDIV_ONE_STATIC}{m}()
in
    UDIV_ONE / g1int2int_int_llint(m)
end

fn recip_of{d:int | ~1048576 <= d; d <= 1048576}(e1: GrayPix, e2: GrayPix, d: int(d)):<> Recip(d) =
    if e1 = e2 then
        0LL
    else if d > 0 then let
        val [r:int] r = recip_magnitude(d)
        prval () = mul_gte_gte_gte{r,d}()
    in
        r
    end else if d < 0 then let
        val [r:int] r = recip_magnitude(~d)
        prval () = mul_gte_gte_gte{r,~d}()
    in
        r
    end else
        0LL

(* FT_UDIV: a / b through the reciprocal r of b, (a r) >> 32. For a <= 256 b it is at most 255:
   a r <= 256 b r <= 256 (2^32 - 1). *)
fn udiv{a,b,r:int | 0 <= a; a <= 256 * b; 0 <= r; r <= UDIV_ONE_STATIC; b * r <= UDIV_ONE_STATIC}(
    a: int(a),
    r: llint(r)
):<> [q:nat | q <= 255] int(q) = let
    prval () = mul_gte_gte_gte{256 * b - a,r}()
    prval () = mul_gte_gte_gte{a,r}()
    val ar = g1int2int_int_llint(a) * r
    prval () = quotient_mul_le{a * r}{4294967296}()
in
    int_of_llint(ar / 4294967296LL)
end

(* ---- gray_render_line (874, the 64-bit variant) ---- *)

(* Where a line ends inside its last cell: the fractions it entered the cell at. *)
typedef Entry = @{
    fx = Frac,
    fy = Frac
}

(* A cell coordinate during a walk: the start's pixel and at most 8192 steps. *)
typedef WalkPix = [v:int | ~16384 <= v; v <= 16384] int(v)

(* The vertical walk up (dy > 0) through left cells of one column: each crossing adds the cover
   of the rest of the cell (FT_INTEGRATE(fy2 - fy1, fx1 * 2)) and enters the cell above at its
   bottom. *)
fun vertical_up{l:nat | l <= 4096}{ey:int | ~2048 <= ey; ey + l <= 2048} .<l>. (
    left: int(l),
    cells: !GrayCells,
    st: &GrayState >> _,
    ex: GrayPix,
    ey: int(ey),
    fx: [f:nat | f < 256] int(f),
    fy: Frac
):<!wrt> Entry =
    if left = 0 then
        @{fx = fx, fy = fy}
    else let
        val () = integrate(cells, st.cell, 256 - fy, fx * 2)
        val () = set_cell(st, ex, ey + 1)
    in
        if left = 1 then
            @{fx = fx, fy = 0}
        else
            vertical_up(left - 1, cells, st, ex, ey + 1, fx, 0)
    end

fun vertical_down{l:nat | l <= 4096}{ey:int | ~2048 <= ey - l; ey <= 2048} .<l>. (
    left: int(l),
    cells: !GrayCells,
    st: &GrayState >> _,
    ex: GrayPix,
    ey: int(ey),
    fx: [f:nat | f < 256] int(f),
    fy: Frac
):<!wrt> Entry =
    if left = 0 then
        @{fx = fx, fy = fy}
    else let
        val () = integrate(cells, st.cell, 0 - fy, fx * 2)
        val () = set_cell(st, ex, ey - 1)
    in
        if left = 1 then
            @{fx = fx, fy = 256}
        else
            vertical_down(left - 1, cells, st, ex, ey - 1, fx, 256)
    end

(* The magnitude of a subpixel difference, bounding it on both sides. *)
fn absval{M:nat | M <= I32_MAX}{v:int | ~M <= v; v <= M}(
    v: int(v)
):<> [u:nat | v <= u; ~v <= u; u <= M] int(u) = if v >= 0 then v else ~v

(* The side of its cell a line leaves by (930): FreeType's tests on prod, in its order; the
   constructor states the test that held. Down is FreeType's else branch, what the three tests
   leave: it divides prod by -dy, in range for 0 <= prod <= -256 dy (a line through a lower
   corner of the cell included, prod + 256 dy = 0 or prod = 0). ExitNone is the rest, where
   FreeType's unsigned division would wrap; no straight line through a cell gets there. *)
datatype LineExit(int,int,int) =
    | {p,dx,dy:int | p - 256 * dx > 0; p <= 0} ExitLeft(p, dx, dy) of ()
    | {p,dx,dy:int | p - 256 * dx + 256 * dy > 0; p - 256 * dx <= 0} ExitUp(p, dx, dy) of ()
    | {p,dx,dy:int | p + 256 * dy >= 0; p - 256 * dx + 256 * dy <= 0} ExitRight(p, dx, dy) of ()
    | {p,dx,dy:int | p >= 0; p + 256 * dy <= 0} ExitDown(p, dx, dy) of ()
    | {p,dx,dy:int} ExitNone(p, dx, dy) of ()

fn line_exit
    {p,dx,dy:int |
        ~536870912 <= p;
        p <= 536870912;
        ~1048576 <= dx;
        dx <= 1048576;
        ~1048576 <= dy;
        dy <= 1048576
    }
(p: int(p), dx: int(dx), dy: int(dy)):<> LineExit(p, dx, dy) = let
    val left = p - dx * 256
    val up = left + dy * 256
    val right = p + dy * 256
in
    if p <= 0 then (
        if left > 0 then
            ExitLeft()
        else if up > 0 then
            ExitUp()
        else if right >= 0 then
            ExitRight()
        else if p >= 0 then
            ExitDown()
        else
            ExitNone()
    ) else if left <= 0 then (
        if up > 0 then
            ExitUp()
        else if right >= 0 then
            ExitRight()
        else
            ExitDown()
    ) else if right < 0 then
        ExitDown()
    else if up <= 0 then
        ExitRight()
    else if right <= 0 then
        ExitDown()
    else
        ExitNone()
end

(* The general walk (prod, 930): the line (dx, dy) leaves each cell by the side prod names, adds
   the cover and area of its part in the cell and enters the next. prod stays within
   256 (|dx| + |dy|) = ab after every step (each side's test bounds it). left counts the cell
   steps still to take: |ex2 - ex1| + |ey2 - ey1| in all, the number of cell sides a straight
   line crosses, so the walk ends in the line's last cell as FreeType's does. *)
fun line_walk
    {l,k:nat | k + l <= 8192}
    {dx,dy:int | ~1048576 <= dx; dx <= 1048576; ~1048576 <= dy; dy <= 1048576}
    {ab:nat |
        256 * dx + 256 * dy <= ab;
        256 * dx - 256 * dy <= ab;
        ~256 * dx + 256 * dy <= ab;
        ~256 * dx - 256 * dy <= ab;
        ab <= 536870912
    }
    {rx,ry:nat |
        rx <= UDIV_ONE_STATIC;
        ~UDIV_ONE_STATIC <= rx * dx;
        rx * dx <= UDIV_ONE_STATIC;
        ry <= UDIV_ONE_STATIC;
        ~UDIV_ONE_STATIC <= ry * dy;
        ry * dy <= UDIV_ONE_STATIC
    }
    {ex,ey:int | ~2048 - k <= ex; ex <= 2048 + k; ~2048 - k <= ey; ey <= 2048 + k}
    {p:int | ~ab <= p; p <= ab}
    .<l>.
(
    left: int(l),
    cells: !GrayCells,
    st: &GrayState >> _,
    dx: int(dx),
    dy: int(dy),
    ab: int(ab),
    rx: llint(rx),
    ry: llint(ry),
    ex: int(ex),
    ey: int(ey),
    fx: Frac,
    fy: Frac,
    prod: int(p)
):<!wrt> Entry =
    if left = 0 then
        @{fx = fx, fy = fy}
    else
        case+ line_exit(prod, dx, dy) of
        | ExitLeft() => let
                (* 936 *)
                val fy2 = udiv{~p,~dx,rx}(~prod, rx)
                val () = integrate(cells, st.cell, fy2 - fy, fx)
                val () = set_cell(st, ex - 1, ey)
            in
                line_walk{l - 1,k + 1}(
                    left - 1,
                    cells,
                    st,
                    dx,
                    dy,
                    ab,
                    rx,
                    ry,
                    ex - 1,
                    ey,
                    256,
                    fy2,
                    prod - dy * 256
                )
            end
        | ExitUp() => let
                (* 947 *)
                val next = prod - dx * 256
                val fx2 = udiv{~(p - 256 * dx),dy,ry}(~next, ry)
                val () = integrate(cells, st.cell, 256 - fy, fx + fx2)
                val () = set_cell(st, ex, ey + 1)
            in
                line_walk{l - 1,k + 1}(
                    left - 1,
                    cells,
                    st,
                    dx,
                    dy,
                    ab,
                    rx,
                    ry,
                    ex,
                    ey + 1,
                    fx2,
                    0,
                    next
                )
            end
        | ExitRight() => let
                (* 958 *)
                val next = prod + dy * 256
                val fy2 = udiv{p + 256 * dy,dx,rx}(next, rx)
                val () = integrate(cells, st.cell, fy2 - fy, fx + 256)
                val () = set_cell(st, ex + 1, ey)
            in
                line_walk{l - 1,k + 1}(
                    left - 1,
                    cells,
                    st,
                    dx,
                    dy,
                    ab,
                    rx,
                    ry,
                    ex + 1,
                    ey,
                    0,
                    fy2,
                    next
                )
            end
        | ExitDown() => let
                (* 969 *)
                val fx2 = udiv{p,~dy,ry}(prod, ry)
                val () = integrate(cells, st.cell, 0 - fy, fx + fx2)
                val () = set_cell(st, ex, ey - 1)
            in
                line_walk{l - 1,k + 1}(
                    left - 1,
                    cells,
                    st,
                    dx,
                    dy,
                    ab,
                    rx,
                    ry,
                    ex,
                    ey - 1,
                    fx2,
                    256,
                    prod + dx * 256
                )
            end
        | ExitNone() =>
            (* not reached: see LineExit *)
            @{fx = fx, fy = fy}

(* The general case: FT_UDIVPREP for the axes the line crosses, prod = dx fy1 - dy fx1. *)
fn slanted_line
    {dx,dy:int | ~1048576 <= dx; dx <= 1048576; ~1048576 <= dy; dy <= 1048576}
    {ex1,ey1,ex2,ey2:int |
        ~2048 <= ex1;
        ex1 <= 2048;
        ~2048 <= ey1;
        ey1 <= 2048;
        ~2048 <= ex2;
        ex2 <= 2048;
        ~2048 <= ey2;
        ey2 <= 2048
    }
(
    cells: !GrayCells,
    st: &GrayState >> _,
    dx: int(dx),
    dy: int(dy),
    ex1: int(ex1),
    ey1: int(ey1),
    ex2: int(ex2),
    ey2: int(ey2),
    fx: [f:nat | f < 256] int(f),
    fy: [f:nat | f < 256] int(f)
):<!wrt> Entry = let
    val [adx:int] adx = absval{1048576}(dx)
    val [ady:int] ady = absval{1048576}(dy)
    val ab = 256 * adx + 256 * ady
    val (px | dxfy) = arith_mul_bounded{1048576,255}(dx, fy)
    val (py | dyfx) = arith_mul_bounded{1048576,255}(dy, fx)
    prval () = arith_mul_bound_lemma{adx,255}(px)
    prval () = arith_mul_bound_lemma{ady,255}(py)
    val rx = recip_of(ex1, ex2, dx)
    val ry = recip_of(ey1, ey2, dy)
    val [sx:int] sx = absval{4096}(ex2 - ex1)
    val [sy:int] sy = absval{4096}(ey2 - ey1)
in
    line_walk{sx + sy,0}(sx + sy, cells, st, dx, dy, ab, rx, ry, ex1, ey1, fx, fy, dxfy - dyfx)
end

(* gray_render_line (874): the line from the current position to (tx, ty). *)
fn render_line(cells: !GrayCells, st: &GrayState >> _, tx: GrayPos, ty: GrayPos):<!wrt> void = let
    val x1 = st.x
    val y1 = st.y
    val ey1 = trunc_of(y1)
    val ey2 = trunc_of(ty)
in
    if (ey1 >= st.h andalso ey2 >= st.h) orelse (ey1 < 0 andalso ey2 < 0) then (
        (* vertical clipping (887) *)
        st.x := tx;
        st.y := ty
    ) else let
        val ex1 = trunc_of(x1)
        val ex2 = trunc_of(tx)
        val fx1 = fract_of(x1)
        val fy1 = fract_of(y1)
        val dx = tx - x1
        val dy = ty - y1
    in
        if ex1 = ex2 andalso ey1 = ey2 then let
            (* inside one cell *)
            val () = integrate(cells, st.cell, fract_of(ty) - fy1, fx1 + fract_of(tx))
        in
            st.x := tx;
            st.y := ty
        end else if dy = 0 then (
            (* any horizontal line (902) *)
            set_cell(st, ex2, ey2);
            st.x := tx;
            st.y := ty
        ) else let
            val entry = (
                if dx = 0 then (
                    if dy > 0 then
                        vertical_up(ey2 - ey1, cells, st, ex1, ey1, fx1, fy1)
                    else
                        vertical_down(ey1 - ey2, cells, st, ex1, ey1, fx1, fy1)
                ) else
                    slanted_line(cells, st, dx, dy, ex1, ey1, ex2, ey2, fx1, fy1)
            ): Entry
            val () = integrate(cells, st.cell, fract_of(ty) - entry.fy, entry.fx + fract_of(tx))
        in
            st.x := tx;
            st.y := ty
        end
    end
end

implement gray_move_to(st, x, y) = let
    (* gray_move_to (1340) *)
    val px = upscale(x)
    val py = upscale(y)
    val () = set_cell(st, trunc_of(px), trunc_of(py))
in
    st.x := px;
    st.y := py
end

implement gray_line_to(cells, st, x, y) = render_line(cells, st, upscale(x), upscale(y))

(* ---- gray_render_conic (1013) ---- *)

(* A DDA sum (P << 32, Q << 32, R << 32): held to 2^61 (clamp: each P is a point of the arc in
   subpixels times 2^32, inside its control hull, so below 2^51; Q and R are below 2^55). *)
stadef DDA_MAX = 2305843009213693952
typedef Dda = [v:int | ~DDA_MAX <= v; v <= DDA_MAX] llint(v)

fn dda_add(a: Dda, b: Dda):<> Dda = let
    val s = a + b
in
    if s > 2305843009213693952LL then
        2305843009213693952LL
    else if s < 0LL - 2305843009213693952LL then
        0LL - 2305843009213693952LL
    else
        s
end

(* A DDA point in subpixels: P >> 32 (an arithmetic shift), on the arc and so inside the control
   hull (clamp: the hull lies within GRAY_POS_MAX; the hold never acts). *)
fn dda_point(p: Dda):<> GrayPos = let
    val q = (
        if p >= 0LL then
            p / 4294967296LL
        else
            0LL - (0LL - p - 1LL) / 4294967296LL - 1LL
    ): [q:int | ~DDA_MAX <= q; q <= DDA_MAX] llint(q)
in
    if q > 524288LL then
        524288
    else if q < 0LL - 524288LL then
        ~524288
    else
        int_of_llint(q)
end

(* The segments of the arc, count of them: P += Q; Q += R; a line to P >> 32. *)
fun conic_steps{n:nat} .<n>. (
    count: int(n),
    cells: !GrayCells,
    st: &GrayState >> _,
    px: Dda,
    py: Dda,
    qx: Dda,
    qy: Dda,
    rx: Dda,
    ry: Dda
):<!wrt> void =
    if count = 0 then
        ()
    else let
        val px2 = dda_add(px, qx)
        val py2 = dda_add(py, qy)
        val () = render_line(cells, st, dda_point(px2), dda_point(py2))
    in
        conic_steps(count - 1, cells, st, px2, py2, dda_add(qx, rx), dda_add(qy, ry), rx, ry)
    end

(* The bisection count (1061): the deviation d shrinks 4-fold per bisection until it is at most
   ONE_PIXEL / 4. pow is 2^shift, starting at 2^16 and halved with every bisection; the arc is
   drawn in 2^16 / pow segments. *)
fun conic_pow{d:nat}{p:int | 2 <= p; p <= 65536} .<p>. (
    d: int(d),
    pow: int(p)
):<> [q:int | 1 <= q; q <= 65536] int(q) = let
    val d2 = d / 4
    val p2 = pow / 2
in
    if d2 <= 64 then
        p2
    else if p2 >= 2 then
        conic_pow(d2, p2)
    else
        p2
end

fn conic_dda(
    cells: !GrayCells,
    st: &GrayState >> _,
    p0x: GrayPos,
    p0y: GrayPos,
    p1x: GrayPos,
    p1y: GrayPos,
    p2x: GrayPos,
    p2y: GrayPos
):<!wrt> void = let
    val bx = p1x - p0x
    val by = p1y - p0y
    val ax = p2x - p1x - bx
    val ay = p2y - p1y - by
    val adx = absval{2097152}(ax)
    val ady = absval{2097152}(ay)
    val d = (if adx >= ady then adx else ady): [d:nat | d <= 2097152] int(d)
in
    if d <= 64 then
        render_line(cells, st, p2x, p2y)
    else let
        val pw = conic_pow(d, 65536)
        val pw64 = g1int2int_int_llint(pw)
        val pw2 = fx_mul{65536,65536}(pw64, pw64)
        (* rx = ax << 2 shift, qx = (bx << (shift + 17)) + rx, px = p0x << 32 *)
        val rx = fx_mul{2097152,4294967296}(g1int2int_int_llint(ax), pw2)
        val ry = fx_mul{2097152,4294967296}(g1int2int_int_llint(ay), pw2)
        val qx = fx_mul{137438953472,65536}(g1int2int_int_llint(bx) * 131072LL, pw64)
        val qy = fx_mul{137438953472,65536}(g1int2int_int_llint(by) * 131072LL, pw64)
        val px = g1int2int_int_llint(p0x) * 4294967296LL
        val py = g1int2int_int_llint(p0y) * 4294967296LL
    in
        conic_steps(quotient(65536, pw), cells, st, px, py, qx + rx, qy + ry, rx * 2LL, ry * 2LL)
    end
end

implement gray_conic_to(cells, st, cx, cy, x, y) = let
    val p1x = upscale(cx)
    and p1y = upscale(cy)
    and p2x = upscale(x)
    and p2y = upscale(y)
    val t0 = trunc_of(st.y)
    and t1 = trunc_of(p1y)
    and t2 = trunc_of(p2y)
in
    if (t0 >= st.h andalso t1 >= st.h andalso t2 >= st.h)
        orelse (t0 < 0 andalso t1 < 0 andalso t2 < 0)
    then (
        (* the arc misses the band (1037) *)
        st.x := p2x;
        st.y := p2y
    ) else
        conic_dda(cells, st, st.x, st.y, p1x, p1y, p2x, p2y)
end

(* ---- gray_render_cubic (1283) ---- *)

(* The work of one cubic arc: each step splits or draws one arc, and 16 levels of bisection
   (FreeType's stack) split at most 2^16 - 1 arcs and draw at most 2^16. *)
#define CUBIC_WORK 131072

fn half_floor{s:int | ~1048576 <= s; s <= 1048576}(s: int(s)):<> GrayPos = ft_floor_div(s, 2)

fn quarter_floor{s:int | ~2097152 <= s; s <= 2097152}(s: int(s)):<> GrayPos = ft_floor_div(s, 4)

fn eighth_floor{s:int | ~4194304 <= s; s <= 4194304}(s: int(s)):<> GrayPos = ft_floor_div(s, 8)

(* One axis of gray_split_cubic (1249): the arc a0 .. a3 becomes the halves a0 b1 b2 b3 and
   b3 b4 b5 a3 (de Casteljau; every average an arithmetic shift, as FreeType's). *)
typedef SplitAxis = @{
    b1 = GrayPos,
    b2 = GrayPos,
    b3 = GrayPos,
    b4 = GrayPos,
    b5 = GrayPos
}

fn split_axis(a0: GrayPos, a1: GrayPos, a2: GrayPos, a3: GrayPos):<> SplitAxis = let
    val a = a0 + a1
    val b = a1 + a2
    val c = a2 + a3
    val b4 = c + b
    val b2 = a + b
in
    @{
        b1 = half_floor(a),
        b2 = quarter_floor(b2),
        b3 = eighth_floor(b2 + b4),
        b4 = quarter_floor(b4),
        b5 = half_floor(c)
    }
end

(* arcs[t] .. arcs[t + 3] is the arc on top, arcs[t] its end and arcs[t + 3] its start (FreeType's
   arc pointer is t); a split leaves the half next to the end below and the half next to the start
   on top, at t + 3. *)
fn split_cubic{t:nat | t + 6 < GRAY_ARCS}(arcs: !GrayArcs, t: int(t)):<!wrt> void = let
    val p0 = arrayptr_get_at<GrayPoint>(arcs, t)
    val p1 = arrayptr_get_at<GrayPoint>(arcs, t + 1)
    val p2 = arrayptr_get_at<GrayPoint>(arcs, t + 2)
    val p3 = arrayptr_get_at<GrayPoint>(arcs, t + 3)
    val sx = split_axis(p0.x, p1.x, p2.x, p3.x)
    val sy = split_axis(p0.y, p1.y, p2.y, p3.y)
    val () = arrayptr_set_at<GrayPoint>(arcs, t + 6, p3)
    val () = arrayptr_set_at<GrayPoint>(arcs, t + 5, @{x = sx.b5, y = sy.b5})
    val () = arrayptr_set_at<GrayPoint>(arcs, t + 4, @{x = sx.b4, y = sy.b4})
    val () = arrayptr_set_at<GrayPoint>(arcs, t + 3, @{x = sx.b3, y = sy.b3})
    val () = arrayptr_set_at<GrayPoint>(arcs, t + 2, @{x = sx.b2, y = sy.b2})
in
    arrayptr_set_at<GrayPoint>(arcs, t + 1, @{x = sx.b1, y = sy.b1})
end

fn far_from_chord(a: GrayPos, b: GrayPos, c: GrayPos):<> bool = let
    val v = 2 * a - 3 * b + c
in
    v > 128 orelse v < ~128
end

(* The arc on top is flat enough to draw when its control points lie within ONE_PIXEL / 2 of the
   chord's trisection points (1316). *)
fn arc_flat{t:nat | t + 3 < GRAY_ARCS}(arcs: !GrayArcs, t: int(t)):<> bool = let
    val p0 = arrayptr_get_at<GrayPoint>(arcs, t)
    val p1 = arrayptr_get_at<GrayPoint>(arcs, t + 1)
    val p2 = arrayptr_get_at<GrayPoint>(arcs, t + 2)
    val p3 = arrayptr_get_at<GrayPoint>(arcs, t + 3)
in
    not(far_from_chord(p0.x, p1.x, p3.x)
        orelse far_from_chord(p0.y, p1.y, p3.y)
        orelse far_from_chord(p3.x, p2.x, p0.x)
        orelse far_from_chord(p3.y, p2.y, p0.y))
end

(* The bisection loop (1312): the arc on top is split, or drawn to its end and popped. An arc on
   a full stack is drawn (FreeType's stack is sized so that it never fills); a walk past its
   budget is cut (GrayArc). *)
fun cubic_walk{n:nat}{t:nat | t + 3 < GRAY_ARCS} .<n,1>. (
    work: Budget(n),
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    t: int(t)
):<!wrt> GrayArc =
    case+ budget_check(work) of
    | BudgetExhausted() => ArcCut()
    | BudgetLeft() =>
        if t + 6 >= GRAY_ARCS_VALUE then
            cubic_draw(work, cells, arcs, st, t)
        else if arc_flat(arcs, t) then
            cubic_draw(work, cells, arcs, st, t)
        else let
            val () = split_cubic(arcs, t)
        in
            cubic_walk(budget_spend(work), cells, arcs, st, t + 3)
        end

(* The arc on top drawn as a line to its end, and popped. *)
and cubic_draw{n:pos}{t:nat | t + 3 < GRAY_ARCS} .<n,0>. (
    work: Budget(n),
    cells: !GrayCells,
    arcs: !GrayArcs,
    st: &GrayState >> _,
    t: int(t)
):<!wrt> GrayArc = let
    val p = arrayptr_get_at<GrayPoint>(arcs, t)
    val () = render_line(cells, st, p.x, p.y)
in
    if t >= 3 then
        cubic_walk(budget_spend(work), cells, arcs, st, t - 3)
    else
        ArcDrawn()
end

implement gray_cubic_to(cells, arcs, st, c1x, c1y, c2x, c2y, x, y) = let
    val p0: GrayPoint = @{x = upscale(x), y = upscale(y)}
    val p1: GrayPoint = @{x = upscale(c2x), y = upscale(c2y)}
    val p2: GrayPoint = @{x = upscale(c1x), y = upscale(c1y)}
    val p3: GrayPoint = @{x = st.x, y = st.y}
    val t0 = trunc_of(p0.y)
    val t1 = trunc_of(p1.y)
    val t2 = trunc_of(p2.y)
    val t3 = trunc_of(p3.y)
in
    if (t0 >= st.h andalso t1 >= st.h andalso t2 >= st.h andalso t3 >= st.h)
        orelse (t0 < 0 andalso t1 < 0 andalso t2 < 0 andalso t3 < 0)
    then (
        (* the arc misses the band (1297) *)
        st.x := p0.x;
        st.y := p0.y;
        ArcDrawn()
    ) else let
        val () = arrayptr_set_at<GrayPoint>(arcs, 0, p0)
        val () = arrayptr_set_at<GrayPoint>(arcs, 1, p1)
        val () = arrayptr_set_at<GrayPoint>(arcs, 2, p2)
        val () = arrayptr_set_at<GrayPoint>(arcs, 3, p3)
    in
        cubic_walk(budget_make(CUBIC_WORK), cells, arcs, st, 0)
    end
end

(* ---- gray_sweep (1729) ---- *)

(* The coverage byte of an area: |area| >> 9, at most 255 (FT_FILL_RULE, 402, non-zero rule; see
   the departure in font_gray.sats). *)
fn coverage_of{v:int | ~4611686018427387904 <= v; v <= 4611686018427387904}(
    area: llint(v)
):<> [c:nat | c <= 255] int(c) = let
    val m = (if area >= 0LL then area else 0LL - area): [m:nat | m <= 4611686018427387904] llint(m)
    val q = m / 512LL
in
    if q > 255LL then 255 else int_of_llint(q)
end

(* The cover a row carries after k cells: each adds at most 2^30 * 512 = 2^39. *)
stadef ROW_COVER_STEP = 549755813888

(* The cells ex .. w - 1 of row y: the cover carried in from the left grows by each cell's cover
   (times ONE_PIXEL * 2) and the pixel takes the coverage of that cover less the cell's area;
   every cell read is cleared. *)
fun sweep_cells
    {l,ex,y,x0,r:nat | ex + l <= 254; y < 254; x0 + ex + l <= 1024; r < 1024}
    {c:int | ~((ex + 1) * ROW_COVER_STEP) <= c; c <= (ex + 1) * ROW_COVER_STEP}
    .<l>.
(
    left: int(l),
    cells: !GrayCells,
    mode: GraySweep,
    atlas: !BufN(1048576),
    ex: int(ex),
    y: int(y),
    x0: int(x0),
    r: int(r),
    cover: llint(c)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val at = y * 256 + ex + 1
        val cell = arrayptr_get_at<GrayCell>(cells, at)
        val () = arrayptr_set_at<GrayCell>(cells, at, @{cover = 0, area = 0LL})
        val carried = cover + g1int2int_int_llint(cell.cover) * 512LL
        val v = (
            case+ mode of
            | SweepDraw() => coverage_of(carried - cell.area)
            | SweepBlank() => 0
        ): [v:nat | v <= 255] int(v)
        val () = bufn_set(atlas, r * 1024 + x0 + ex, v)
    in
        sweep_cells(left - 1, cells, mode, atlas, ex + 1, y, x0, r, carried)
    end

(* Row y of the box goes to atlas row y0 + h - 1 - y (FreeType's rows run upward). *)
fun sweep_rows
    {l,y,x0,y0,w,h:nat | y + l == h; x0 + w <= 1024; y0 + h <= 1024; 1 <= w; w <= 254; h <= 254}
    .<l>.
(
    left: int(l),
    cells: !GrayCells,
    mode: GraySweep,
    atlas: !BufN(1048576),
    x0: int(x0),
    y0: int(y0),
    w: int(w),
    h: int(h),
    y: int(y)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val first = arrayptr_get_at<GrayCell>(cells, y * 256)
        val () = arrayptr_set_at<GrayCell>(cells, y * 256, @{cover = 0, area = 0LL})
        val cover = g1int2int_int_llint(first.cover) * 512LL
        val () = sweep_cells(w, cells, mode, atlas, 0, y, x0, y0 + h - 1 - y, cover)
    in
        sweep_rows(left - 1, cells, mode, atlas, x0, y0, w, h, y + 1)
    end

implement gray_sweep(cells, mode, atlas, x0, y0, w, h) =
    sweep_rows(h, cells, mode, atlas, x0, y0, w, h, 0)
