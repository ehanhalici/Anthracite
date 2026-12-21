(* The grey rasterizer and the outline decomposition (data_font/raster/font_gray.sats,
   font_decompose.sats) against bytes of FreeType's algorithm: each outline's pixel box, whether
   it is refused, and the Adler-32 sum of its coverage rows, computed by an independent integer
   reimplementation of freetype-2.14.3 ftgrays.c and ftoutln.c (byte-equal to FreeType on the
   embedded faces) with the |area| >> 9 fill rule. Lines in every direction and across many
   cells, a counter-clockwise contour, a hole, conic arcs (all off-curve, first off and last on,
   a deep one), cubic arcs, a box cut at 254 pixels, negative coordinates and refused outlines.
   Each outline is drawn twice: the cells are left clear. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/raster/font_gray.sats"
staload "data_font/raster/font_decompose.sats"

fn coord_put{i:nat | i < OUTLINE_POINTS}(axis: !OutlineAxis, i: int(i), v: OutlineCoord): void =
    arrayptr_set_at<OutlineCoord>(axis, i2sz(i), v)

fn end_put{i:nat | i < OUTLINE_CONTOURS}(ends: !OutlineEnds, i: int(i), v: ContourEnd): void =
    arrayptr_set_at<ContourEnd>(ends, i2sz(i), v)

(* Adler-32 of rows 0 .. h - 1, columns 0 .. w - 1 of the atlas. *)
fun adler_row{x,w,y:nat | x <= w; w <= 254; y < 254} .<w-x>. (
    atlas: !BufN(1048576),
    x: int(x),
    w: int(w),
    y: int(y),
    a: natLt(65521),
    b: natLt(65521)
):<> @(natLt(65521), natLt(65521)) =
    if x >= w then
        @(a, b)
    else let
        val a2 = (a + bufn_get(atlas, y * 1024 + x)) % 65521
        val b2 = (b + a2) % 65521
    in
        adler_row(atlas, x + 1, w, y, a2, b2)
    end

fun adler_rows{y,w,h:nat | y <= h; w <= 254; h <= 254} .<h-y>. (
    atlas: !BufN(1048576),
    y: int(y),
    w: int(w),
    h: int(h),
    a: natLt(65521),
    b: natLt(65521)
):<> @(natLt(65521), natLt(65521)) =
    if y >= h then
        @(a, b)
    else let
        val ab = adler_row(atlas, 0, w, y, a, b)
    in
        adler_rows(atlas, y + 1, w, h, ab.0, ab.1)
    end

typedef Drawn = @{
    box = PixelBox,
    refused = int,
    sum_a = int,
    sum_b = int
}

fn sweep_mode(d: Decomposed):<> GraySweep =
    case+ d of
    | DecomposeDrawn() => SweepDraw()
    | DecomposeInvalid() => SweepBlank()

fn refused_of(d: Decomposed):<> int =
    case+ d of
    | DecomposeDrawn() => 0
    | DecomposeInvalid() => 1

fn draw{np:nat | np <= OUTLINE_POINTS}{nc:nat | nc <= OUTLINE_CONTOURS}(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds,
    npts: int(np),
    ncont: int(nc)
): Drawn = let
    val b = outline_pixel_box(xs, ys, npts)
    val w = b.w
    val h = b.h
in
    if w < 1 then
        @{box = b, refused = 0, sum_a = 1, sum_b = 0}
    else if h < 1 then
        @{box = b, refused = 0, sum_a = 1, sum_b = 0}
    else let
        var st = gray_start(w, h)
        val d = outline_decompose(
            cells,
            arcs,
            st,
            xs,
            ys,
            tags,
            ends,
            npts,
            ncont,
            box_origin_x(b),
            box_origin_y(b)
        )
        val () = gray_sweep(cells, sweep_mode(d), atlas, 0, 0, w, h)
        val sum = adler_rows(atlas, 0, w, h, 1, 0)
    in
        @{box = b, refused = refused_of(d), sum_a = sum.0, sum_b = sum.1}
    end
end

fn expect(name: string, what: string, got: int, want: int): [x:nat | x <= 1] int(x) = let
    val miss = test_miss(got = want)
    val () =
        if miss > 0 then
            println!(
                "event=font_gray_contract status=failed case=",
                name,
                " ",
                what,
                " got=",
                got,
                " want=",
                want
            )
        else
            ()
in
    miss
end

fn check(
    name: string,
    d: Drawn,
    left: int,
    top: int,
    w: int,
    h: int,
    refused: int,
    sum_a: int,
    sum_b: int
): [x:nat | x <= 7] int(x) =
    expect(name, "left", d.box.left, left)
        + expect(name, "top", d.box.top, top)
        + expect(name, "w", d.box.w, w)
        + expect(name, "h", d.box.h, h)
        + expect(name, "refused", d.refused, refused)
        + expect(name, "sum a", d.sum_a, sum_a)
        + expect(name, "sum b", d.sum_b, sum_b)

(* triangle *)
fn case_0(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 64)
    val () = coord_put(ys, 0, 64)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 320)
    val () = coord_put(ys, 1, 600)
    val () = bufn_set(tags, 1, 1)
    val () = coord_put(xs, 2, 640)
    val () = coord_put(ys, 2, 128)
    val () = bufn_set(tags, 2, 1)
    val () = end_put(ends, 0, 2)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
in
    check("triangle", first, 1, 10, 9, 9, 0, 9108, 47)
        + check("triangle again", again, 1, 10, 9, 9, 0, 9108, 47)
end

(* ccw square *)
fn case_1(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 37)
    val () = coord_put(ys, 0, 21)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 421)
    val () = coord_put(ys, 1, 21)
    val () = bufn_set(tags, 1, 1)
    val () = coord_put(xs, 2, 421)
    val () = coord_put(ys, 2, 405)
    val () = bufn_set(tags, 2, 1)
    val () = coord_put(xs, 3, 37)
    val () = coord_put(ys, 3, 405)
    val () = bufn_set(tags, 3, 1)
    val () = end_put(ends, 0, 3)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
in
    check("ccw square", first, 0, 7, 7, 7, 0, 9190, 21403)
        + check("ccw square again", again, 0, 7, 7, 7, 0, 9190, 21403)
end

(* thin diagonal *)
fn case_2(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 0)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 90)
    val () = coord_put(ys, 1, 0)
    val () = bufn_set(tags, 1, 1)
    val () = coord_put(xs, 2, 1290)
    val () = coord_put(ys, 2, 1100)
    val () = bufn_set(tags, 2, 1)
    val () = coord_put(xs, 3, 1200)
    val () = coord_put(ys, 3, 1100)
    val () = bufn_set(tags, 3, 1)
    val () = end_put(ends, 0, 3)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
in
    check("thin diagonal", first, 0, 18, 21, 18, 0, 6161, 3943)
        + check("thin diagonal again", again, 0, 18, 21, 18, 0, 6161, 3943)
end

(* hole *)
fn case_3(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 0)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 0)
    val () = coord_put(ys, 1, 700)
    val () = bufn_set(tags, 1, 1)
    val () = coord_put(xs, 2, 700)
    val () = coord_put(ys, 2, 700)
    val () = bufn_set(tags, 2, 1)
    val () = coord_put(xs, 3, 700)
    val () = coord_put(ys, 3, 0)
    val () = bufn_set(tags, 3, 1)
    val () = coord_put(xs, 4, 200)
    val () = coord_put(ys, 4, 200)
    val () = bufn_set(tags, 4, 1)
    val () = coord_put(xs, 5, 500)
    val () = coord_put(ys, 5, 200)
    val () = bufn_set(tags, 5, 1)
    val () = coord_put(xs, 6, 500)
    val () = coord_put(ys, 6, 500)
    val () = bufn_set(tags, 6, 1)
    val () = coord_put(xs, 7, 200)
    val () = coord_put(ys, 7, 500)
    val () = bufn_set(tags, 7, 1)
    val () = end_put(ends, 0, 3)
    val () = end_put(ends, 1, 7)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 8, 2)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 8, 2)
in
    check("hole", first, 0, 11, 11, 11, 0, 24926, 6813)
        + check("hole again", again, 0, 11, 11, 11, 0, 24926, 6813)
end

(* conic ring *)
fn case_4(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 773)
    val () = coord_put(ys, 0, 403)
    val () = bufn_set(tags, 0, 0)
    val () = coord_put(xs, 1, 661)
    val () = coord_put(ys, 1, 134)
    val () = bufn_set(tags, 1, 0)
    val () = coord_put(xs, 2, 393)
    val () = coord_put(ys, 2, 23)
    val () = bufn_set(tags, 2, 0)
    val () = coord_put(xs, 3, 124)
    val () = coord_put(ys, 3, 134)
    val () = bufn_set(tags, 3, 0)
    val () = coord_put(xs, 4, 13)
    val () = coord_put(ys, 4, 402)
    val () = bufn_set(tags, 4, 0)
    val () = coord_put(xs, 5, 124)
    val () = coord_put(ys, 5, 671)
    val () = bufn_set(tags, 5, 0)
    val () = coord_put(xs, 6, 392)
    val () = coord_put(ys, 6, 783)
    val () = bufn_set(tags, 6, 0)
    val () = coord_put(xs, 7, 661)
    val () = coord_put(ys, 7, 671)
    val () = bufn_set(tags, 7, 0)
    val () = end_put(ends, 0, 7)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 8, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 8, 1)
in
    check("conic ring", first, 0, 13, 13, 13, 0, 24040, 21065)
        + check("conic ring again", again, 0, 13, 13, 13, 0, 24040, 21065)
end

(* conic first, last on *)
fn case_5(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 100)
    val () = coord_put(ys, 0, 600)
    val () = bufn_set(tags, 0, 0)
    val () = coord_put(xs, 1, 600)
    val () = coord_put(ys, 1, 600)
    val () = bufn_set(tags, 1, 1)
    val () = coord_put(xs, 2, 600)
    val () = coord_put(ys, 2, 100)
    val () = bufn_set(tags, 2, 0)
    val () = coord_put(xs, 3, 100)
    val () = coord_put(ys, 3, 100)
    val () = bufn_set(tags, 3, 1)
    val () = end_put(ends, 0, 3)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
in
    check("conic first, last on", first, 1, 10, 9, 9, 0, 10212, 22774)
        + check("conic first, last on again", again, 1, 10, 9, 9, 0, 10212, 22774)
end

(* conic deep *)
fn case_6(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 0)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 3000)
    val () = coord_put(ys, 1, 6000)
    val () = bufn_set(tags, 1, 0)
    val () = coord_put(xs, 2, 6000)
    val () = coord_put(ys, 2, 0)
    val () = bufn_set(tags, 2, 1)
    val () = end_put(ends, 0, 2)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
in
    check("conic deep", first, 0, 94, 94, 94, 0, 25581, 63645)
        + check("conic deep again", again, 0, 94, 94, 94, 0, 25581, 63645)
end

(* cubic blob *)
fn case_7(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 50)
    val () = coord_put(ys, 0, 50)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 50)
    val () = coord_put(ys, 1, 700)
    val () = bufn_set(tags, 1, 2)
    val () = coord_put(xs, 2, 900)
    val () = coord_put(ys, 2, 800)
    val () = bufn_set(tags, 2, 2)
    val () = coord_put(xs, 3, 800)
    val () = coord_put(ys, 3, 60)
    val () = bufn_set(tags, 3, 1)
    val () = coord_put(xs, 4, 500)
    val () = coord_put(ys, 4, (0 - 100))
    val () = bufn_set(tags, 4, 2)
    val () = coord_put(xs, 5, 200)
    val () = coord_put(ys, 5, 40)
    val () = bufn_set(tags, 5, 2)
    val () = end_put(ends, 0, 5)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 6, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 6, 1)
in
    check("cubic blob", first, 0, 13, 15, 15, 0, 21803, 17694)
        + check("cubic blob again", again, 0, 13, 15, 15, 0, 21803, 17694)
end

(* cubic s *)
fn case_8(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 0)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 2500)
    val () = coord_put(ys, 1, 3000)
    val () = bufn_set(tags, 1, 2)
    val () = coord_put(xs, 2, (0 - 1000))
    val () = coord_put(ys, 2, 3000)
    val () = bufn_set(tags, 2, 2)
    val () = coord_put(xs, 3, 1500)
    val () = coord_put(ys, 3, 0)
    val () = bufn_set(tags, 3, 1)
    val () = end_put(ends, 0, 3)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
in
    check("cubic s", first, (0 - 16), 47, 56, 47, 0, 2098, 46998)
        + check("cubic s again", again, (0 - 16), 47, 56, 47, 0, 2098, 46998)
end

(* mixed *)
fn case_9(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 10)
    val () = coord_put(ys, 0, 10)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 300)
    val () = coord_put(ys, 1, 900)
    val () = bufn_set(tags, 1, 0)
    val () = coord_put(xs, 2, 600)
    val () = coord_put(ys, 2, 10)
    val () = bufn_set(tags, 2, 1)
    val () = coord_put(xs, 3, 650)
    val () = coord_put(ys, 3, 400)
    val () = bufn_set(tags, 3, 2)
    val () = coord_put(xs, 4, 900)
    val () = coord_put(ys, 4, 400)
    val () = bufn_set(tags, 4, 2)
    val () = coord_put(xs, 5, 950)
    val () = coord_put(ys, 5, 10)
    val () = bufn_set(tags, 5, 1)
    val () = end_put(ends, 0, 5)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 6, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 6, 1)
in
    check("mixed", first, 0, 15, 15, 15, 0, 15487, 46298)
        + check("mixed again", again, 0, 15, 15, 15, 0, 15487, 46298)
end

(* wide cut *)
fn case_10(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 0)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 0)
    val () = coord_put(ys, 1, 300)
    val () = bufn_set(tags, 1, 1)
    val () = coord_put(xs, 2, 19500)
    val () = coord_put(ys, 2, 300)
    val () = bufn_set(tags, 2, 1)
    val () = coord_put(xs, 3, 19500)
    val () = coord_put(ys, 3, 0)
    val () = bufn_set(tags, 3, 1)
    val () = end_put(ends, 0, 3)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
in
    check("wide cut", first, 0, 5, 254, 5, 0, 41701, 58884)
        + check("wide cut again", again, 0, 5, 254, 5, 0, 41701, 58884)
end

(* negative origin *)
fn case_11(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, (0 - 900))
    val () = coord_put(ys, 0, (0 - 700))
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, (0 - 900))
    val () = coord_put(ys, 1, 140)
    val () = bufn_set(tags, 1, 0)
    val () = coord_put(xs, 2, (0 - 100))
    val () = coord_put(ys, 2, 130)
    val () = bufn_set(tags, 2, 1)
    val () = coord_put(xs, 3, (0 - 90))
    val () = coord_put(ys, 3, (0 - 650))
    val () = bufn_set(tags, 3, 1)
    val () = end_put(ends, 0, 3)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 4, 1)
in
    check("negative origin", first, (0 - 15), 3, 14, 14, 0, 33412, 21791)
        + check("negative origin again", again, (0 - 15), 3, 14, 14, 0, 33412, 21791)
end

(* invalid cubic first *)
fn case_12(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 0)
    val () = bufn_set(tags, 0, 2)
    val () = coord_put(xs, 1, 300)
    val () = coord_put(ys, 1, 300)
    val () = bufn_set(tags, 1, 2)
    val () = coord_put(xs, 2, 600)
    val () = coord_put(ys, 2, 0)
    val () = bufn_set(tags, 2, 1)
    val () = end_put(ends, 0, 2)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
in
    check("invalid cubic first", first, 0, 5, 10, 5, 1, 1, 50)
        + check("invalid cubic first again", again, 0, 5, 10, 5, 1, 1, 50)
end

(* invalid lone cubic *)
fn case_13(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 0)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 300)
    val () = coord_put(ys, 1, 600)
    val () = bufn_set(tags, 1, 2)
    val () = coord_put(xs, 2, 600)
    val () = coord_put(ys, 2, 0)
    val () = bufn_set(tags, 2, 1)
    val () = end_put(ends, 0, 2)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
in
    check("invalid lone cubic", first, 0, 10, 10, 10, 1, 1, 100)
        + check("invalid lone cubic again", again, 0, 10, 10, 10, 1, 1, 100)
end

(* flat *)
fn case_14(
    cells: !GrayCells,
    arcs: !GrayArcs,
    atlas: !BufN(1048576),
    xs: !OutlineAxis,
    ys: !OutlineAxis,
    tags: !BufN(8192),
    ends: !OutlineEnds
): [x:nat | x <= 14] int(x) = let
    val () = coord_put(xs, 0, 0)
    val () = coord_put(ys, 0, 100)
    val () = bufn_set(tags, 0, 1)
    val () = coord_put(xs, 1, 640)
    val () = coord_put(ys, 1, 100)
    val () = bufn_set(tags, 1, 1)
    val () = coord_put(xs, 2, 640)
    val () = coord_put(ys, 2, 100)
    val () = bufn_set(tags, 2, 1)
    val () = end_put(ends, 0, 2)
    val first = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
    val again = draw(cells, arcs, atlas, xs, ys, tags, ends, 3, 1)
in
    check("flat", first, 0, 2, 10, 1, 0, 1, 10) + check("flat again", again, 0, 2, 10, 1, 0, 1, 10)
end

implement main0() = let
    val cells = gray_cells_make()
    val arcs = gray_arcs_make()
    val atlas = bufn_make(1048576)
    val xs = outline_axis_make()
    val ys = outline_axis_make()
    val tags = bufn_make(8192)
    val ends = outline_ends_make()
    val errors =
        case_0(cells, arcs, atlas, xs, ys, tags, ends)
            + case_1(cells, arcs, atlas, xs, ys, tags, ends)
            + case_2(cells, arcs, atlas, xs, ys, tags, ends)
            + case_3(cells, arcs, atlas, xs, ys, tags, ends)
            + case_4(cells, arcs, atlas, xs, ys, tags, ends)
            + case_5(cells, arcs, atlas, xs, ys, tags, ends)
            + case_6(cells, arcs, atlas, xs, ys, tags, ends)
            + case_7(cells, arcs, atlas, xs, ys, tags, ends)
            + case_8(cells, arcs, atlas, xs, ys, tags, ends)
            + case_9(cells, arcs, atlas, xs, ys, tags, ends)
            + case_10(cells, arcs, atlas, xs, ys, tags, ends)
            + case_11(cells, arcs, atlas, xs, ys, tags, ends)
            + case_12(cells, arcs, atlas, xs, ys, tags, ends)
            + case_13(cells, arcs, atlas, xs, ys, tags, ends)
            + case_14(cells, arcs, atlas, xs, ys, tags, ends)
    val () = gray_cells_free(cells)
    val () = gray_arcs_free(arcs)
    val () = bufn_free(atlas)
    val () = outline_axis_free(xs)
    val () = outline_axis_free(ys)
    val () = bufn_free(tags)
    val () = outline_ends_free(ends)
in
    println!("event=font_gray_contracts errors=", errors)
end
