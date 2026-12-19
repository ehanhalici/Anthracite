#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"
#include "foundation/saturating.hats"

(* 4x vertical sub-scanline + 1/16px horizontal analytical coverage rasterizer. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_math.sats"
staload "data_font/private/font_scan.sats"

macdef SUBPIX_SCALE = 16
macdef SUBSCAN_LINES = 4
macdef MAX_ROW_CROSSINGS = 250

(* A row holds at most 250 crossings; each takes two words of the contour-end table, so
   every crossing word index 2c+1 < 512 is proven from c < 250. *)
typedef Crossings = [c:nat | c <= 250] int(c)

(* The crossing of the edge with the sub-scanline y_sub (y0 <> y1 and the line lies between
   them). The differences are taken in doubles: both ends are exact in a double, so the
   difference is the int one whenever that does not overflow. *)
fn collect_cross{c:nat | c < 250}{e:nat | e < EDGE_CAP}(
    f: !Font,
    y_sub: int,
    e: int(e),
    nc: int(c)
):<1> Crossings = let
    val y0 = edge_get(f, e, 1)
    val y1 = edge_get(f, e, 3)
    val x0 = edge_get(f, e, 0)
    val x1 = edge_get(f, e, 2)
    val t = (n_i2d(y_sub) - n_i2d(y0)) / (n_i2d(y1) - n_i2d(y0))
    val x = iround(n_i2d(x0) + t * (n_i2d(x1) - n_i2d(x0)))
    val dir = if y1 > y0 then 1 else ~1
    val () = end_set(f, nc * 2, x)
    val () = end_set(f, nc * 2 + 1, dir)
in
    nc + 1
end

fn cross_step{c:nat | c < 250}{e:nat | e < EDGE_CAP}(
    f: !Font,
    y_sub: int,
    e: int(e),
    nc: int(c)
):<1> Crossings = let
    val y0 = edge_get(f, e, 1)
    val y1 = edge_get(f, e, 3)
    val hit = (y0 <= y_sub andalso y1 > y_sub) orelse (y1 <= y_sub andalso y0 > y_sub)
in
    if y0 = y1 then
        nc
    else if hit then
        collect_cross(f, y_sub, e, nc)
    else
        nc
end

(* left edges remain from index e on: e + left stays within the edge table. *)
fun collect_walk{k,e,c:nat | e + k <= EDGE_CAP; c <= 250} .<k>. (
    left: int(k),
    f: !Font,
    y_sub: int,
    e: int(e),
    nc: int(c)
):<1> Crossings =
    if left = 0 then
        nc
    else if nc >= MAX_ROW_CROSSINGS then
        nc
    else
        collect_walk(left - 1, f, y_sub, e + 1, cross_step(f, y_sub, e, nc))

(* The swap bubbles cell i down; cells 2i and 2i+1 stay below the 512-word table. *)
fun cross_swap{i:nat | i <= 250} .<i>. (f: !Font, i: int(i)):<!wrt> void =
    if i = 0 then
        ()
    else let
        val x = end_get(f, i * 2)
        val xp = end_get(f, (i - 1) * 2)
    in
        if x >= xp then
            ()
        else let
            val d = end_get(f, i * 2 + 1)
            val dp = end_get(f, (i - 1) * 2 + 1)
            val () = end_set(f, i * 2, xp)
            val () = end_set(f, i * 2 + 1, dp)
            val () = end_set(f, (i - 1) * 2, x)
            val () = end_set(f, (i - 1) * 2 + 1, d)
        in
            cross_swap(f, i - 1)
        end
    end

fun cross_sort_walk{k,i:nat | i + k <= 251} .<k>. (left: int(k), f: !Font, i: int(i)):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = cross_swap(f, i)
    in
        cross_sort_walk(left - 1, f, i + 1)
    end

fn cross_sort(f: !Font, n: Crossings):<!wrt> void =
    if n <= 1 then
        ()
    else
        cross_sort_walk(n - 1, f, 1)

(* Spans lie inside the glyph box [0, bw): a pixel of the span takes amt of coverage, at most 64.
   The caller proves px < bw and 0 < amt, so no pixel is clipped and no empty amount is dropped. *)
fn add_cov_px{px,w,amt:nat | px < w; w <= 1024; 0 < amt; amt <= 16384}(
    f: !Font,
    px: int(px),
    bw: int(w),
    amt: int(amt)
):<!wrt> void = let
    val sum = cov_get(f, px) + amt
in
    cov_set(f, px, if sum < 64 then sum else 64)
end

fun fill_mid_cov{n,px,w:nat | px + n <= w; w <= 1024} .<n>. (
    left: int(n),
    f: !Font,
    px: int(px),
    bw: int(w)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = add_cov_px(f, px, bw, SUBPIX_SCALE)
    in
        fill_mid_cov(left - 1, f, px + 1, bw)
    end

(* The pixels from px0 to px1 of one span [a, b) in sixteenths, a < b <= 16 bw: the first and
   last pixel take their part, the pixels between take a whole pixel each. px0 < px1 holds
   here, so no pixel is out of the box and no part is empty. *)
fn paint_span_pixels{a,b,w:nat | a < b; b <= 16 * w; w <= 1024}(
    f: !Font,
    bw: int(w),
    a: int(a),
    b: int(b)
):<!wrt> void = let
    val px0 = a / SUBPIX_SCALE
    val px1 = (b - 1) / SUBPIX_SCALE
in
    if px0 = px1 then
        add_cov_px(f, px0, bw, b - a)
    else let
        val left_amt = SUBPIX_SCALE - a % SUBPIX_SCALE
        val right_amt = b - px1 * SUBPIX_SCALE
        val () = add_cov_px(f, px0, bw, left_amt)
        val () = fill_mid_cov(px1 - (px0 + 1), f, px0 + 1, bw)
    in
        add_cov_px(f, px1, bw, right_amt)
    end
end

(* The span [a, b) in sixteenths of the box [0, bw), once both ends are inside it on the left
   (a >= 0) and on the right (b <= 16 bw): empty or reversed, it paints nothing. *)
fn paint_clipped{a,b,w:int | a >= 0; b <= 16 * w; w <= 1024; w >= 0}(
    f: !Font,
    bw: int(w),
    a: int(a),
    b: int(b)
):<!wrt> void =
    if a < b then
        paint_span_pixels(f, bw, a, b)
    else
        ()

fn paint_from{a,w:nat | w <= 1024}(f: !Font, bw: int(w), a: int(a), cur_x: I32):<!wrt> void = let
    val edge = bw * SUBPIX_SCALE
in
    if cur_x < edge then
        paint_clipped(f, bw, a, cur_x)
    else
        paint_clipped(f, bw, a, edge)
end

(* The span between two crossings, clipped to the glyph box: a span starting off-screen draws
   from pixel 0 and one ending past the box stops at its edge. *)
fn paint_sub_span{w:nat | w <= 1024}(f: !Font, bw: int(w), prev_x: I32, cur_x: I32):<!wrt> void =
    if prev_x < 0 then
        paint_from(f, bw, 0, cur_x)
    else
        paint_from(f, bw, prev_x, cur_x)

(* left crossings remain from index i on: 2i and 2i+1 stay inside the crossing words. *)
fun wind_sub_walk{k,i:nat | i + k <= 250}{w:nat | w <= 1024} .<k>. (
    left: int(k),
    f: !Font,
    bw: int(w),
    i: int(i),
    w: int,
    prev: I32
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val x = end_get(f, i * 2)
        val d = end_get(f, i * 2 + 1)
        val () =
            if w <> 0 then
                paint_sub_span(f, bw, prev, x)
            else
                ()
    in
        wind_sub_walk(left - 1, f, bw, i + 1, saturating_sum(w, d), x)
    end

fun zero_row_cov{n,i:nat | i + n <= COVERAGE_CAP} .<n>. (
    left: int(n),
    f: !Font,
    px: int(i)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = cov_set(f, px, 0)
    in
        zero_row_cov(left - 1, f, px + 1)
    end

(* The sub-scanlines sy .. 3 of pixel row py: each is the row's 16 * py + 4 * sy + 2 sixteenth. *)
fun scan_sub_lines
    {n,py,sy:nat | py < 1024; sy + n <= 4}
    {w:nat | w <= 1024}
    {ne:nat | ne <= EDGE_CAP}
    .<n>.
(left: int(n), f: !Font, bw: int(w), py: int(py), sy: int(sy), ne: int(ne)):<1> void =
    if left = 0 then
        ()
    else let
        val y_sub = py * SUBPIX_SCALE + sy * 4 + 2
        val nc = collect_walk(ne, f, y_sub, 0, 0)
        val () = cross_sort(f, nc)
        val () = wind_sub_walk(nc, f, bw, 0, 0, 0)
    in
        scan_sub_lines(left - 1, f, bw, py, sy + 1, ne)
    end

(* Small sizes (18 px and below) boost a partly covered pixel a little: a0 + a0 (255 - a0) / 640. *)
fn boost_alpha{a:nat | a <= 255}(a0: int(a)):<> [r:nat | r <= 255] int(r) = let
    val [p:int] (pf | prod) = arith_mul_bounded{255,255}(a0, 255 - a0)
    prval () = mul_nat_nat_nat(pf)
    val boosted = a0 + prod / 640
in
    if boosted < 255 then boosted else 255
end

fn alpha_of{a:nat | a <= 255}(f: !Font, a0: int(a)):<> [r:nat | r <= 255] int(r) =
    if font_get_px(f) > 18 then
        a0
    else if a0 > 0 then
        boost_alpha(a0)
    else
        a0

(* The coverage of a pixel (a byte, at most 64 in practice) as an alpha of 0..255. *)
fn cov_to_alpha{c:nat | c < 256}(f: !Font, cov_val: int(c)):<> [a:nat | a <= 255] int(a) = let
    val q = (cov_val * 255 + 32) / 64
in
    if q < 255 then
        alpha_of(f, q)
    else
        alpha_of(f, 255)
end

(* The glyph box [x0, x0+w) x [y0, y0+h) lies inside the 1024 x 1024 atlas (the type of
   raster_scan_to_atlas), so every atlas coordinate below is proven. *)
fun emit_row_to_atlas
    {n,px:nat}
    {x0,y0,py,w:nat | px + n <= w; x0 + w <= 1024; y0 + py < 1024; w <= 1024}
    .<n>.
(
    left: int(n),
    f: !Font,
    x0: int(x0),
    y0: int(y0),
    py: int(py),
    px: int(px),
    w: int(w)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val alpha = cov_to_alpha(f, cov_get(f, px))
        val () = atlas_set(f, x0 + px, y0 + py, alpha)
    in
        emit_row_to_atlas(left - 1, f, x0, y0, py, px + 1, w)
    end

fun scan_atlas_rows
    {n,py:nat}
    {x0,y0,w,h:nat | py + n <= h; x0 + w <= 1024; y0 + h <= 1024; w <= 1024}
    {ne:nat | ne <= EDGE_CAP}
    .<n>.
(
    left: int(n),
    f: !Font,
    x0: int(x0),
    y0: int(y0),
    bw: int(w),
    bh: int(h),
    py: int(py),
    ne: int(ne)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = zero_row_cov(bw, f, 0)
        val () = scan_sub_lines(4, f, bw, py, 0, ne)
        val () = emit_row_to_atlas(bw, f, x0, y0, py, 0, bw)
    in
        scan_atlas_rows(left - 1, f, x0, y0, bw, bh, py + 1, ne)
    end

(* The rounded size is the one value of a box side that enters as a plain int: parsed once into its
   range, then 2 more than it, held to 2 .. 254 (the clamp of max(2, min(254, size + 2))). *)
implement glyph_box_side(d) = let
    val size = int_of_llint(llint_of_any_int(iround(d)))
in
    if size < 0 then
        2
    else if size > 252 then
        254
    else
        size + 2
end

implement raster_scan_to_atlas(f, x0, y0, bw, bh) =
    scan_atlas_rows(bh, f, x0, y0, bw, bh, 0, font_get_edge_count(f))
