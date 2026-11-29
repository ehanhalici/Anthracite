#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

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

fun collect_cross{c:nat | c < 250}{e:nat | e < EDGE_CAP}(
    f: !Font,
    y_sub: int,
    e: int(e),
    nc: int(c)
): Crossings = let
    val y0 = edge_get(f, e, 1)
    val y1 = edge_get(f, e, 3)
    val x0 = edge_get(f, e, 0)
    val x1 = edge_get(f, e, 2)
    val t = n_i2d(y_sub - y0) / n_i2d(y1 - y0)
    val x = iround(n_i2d(x0) + t * n_i2d(x1 - x0))
    val dir = if y1 > y0 then 1 else ~1
    val () = end_set(f, nc * 2, x)
    val () = end_set(f, nc * 2 + 1, dir)
in
    nc + 1
end

fun cross_step{c:nat | c < 250}{e:nat | e < EDGE_CAP}(
    f: !Font,
    y_sub: int,
    e: int(e),
    nc: int(c)
): Crossings = let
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
): Crossings =
    if left = 0 then
        nc
    else if nc >= MAX_ROW_CROSSINGS then
        nc
    else
        collect_walk(left - 1, f, y_sub, e + 1, cross_step(f, y_sub, e, nc))

(* The swap bubbles cell i down; cells 2i and 2i+1 stay below the 512-word table. *)
fun cross_swap{i:nat | i <= 250} .<i>. (f: !Font, i: int(i)): void =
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

fun cross_sort_walk{k,i:nat | i + k <= 251} .<k>. (left: int(k), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = cross_swap(f, i)
    in
        cross_sort_walk(left - 1, f, i + 1)
    end

fun cross_sort(f: !Font, n: Crossings): void =
    if n <= 1 then
        ()
    else
        cross_sort_walk(n - 1, f, 1)

(* Spans are clipped to the glyph box: a pixel outside [0, bw) takes no coverage. *)
fun add_cov_px{w:nat | w <= 1024}(f: !Font, px: int, bw: int(w), amt: int): void = let
    val p = airlock_int(px)
in
    if p < 0 then
        ()
    else if p >= bw then
        ()
    else if igt(amt, 0) then
        cov_set(f, p, imin(64, iadd(cov_get(f, p), amt)))
    else
        ()
end

fun fill_mid_cov{n:nat}{w:nat | w <= 1024} .<n>. (
    left: int(n),
    f: !Font,
    px: int,
    bw: int(w)
): void =
    if left = 0 then
        ()
    else let
        val () = add_cov_px(f, px, bw, SUBPIX_SCALE)
    in
        fill_mid_cov(left - 1, f, iadd(px, 1), bw)
    end

fun paint_sub_span{w:nat | w <= 1024}(f: !Font, bw: int(w), prev_x: int, cur_x: int): void = let
    (* clamp: pixel window clipped on the left edge: a span starting off-screen draws from pixel 0 *)
    val a = imax(0, prev_x)
    val b = imin(imul(airlock_int0(bw), SUBPIX_SCALE), cur_x)
in
    if ilt(a, b) then let
        val px0 = idiv(a, SUBPIX_SCALE)
        val px1 = idiv(isub(b, 1), SUBPIX_SCALE)
    in
        if ieq(px0, px1) then
            add_cov_px(f, px0, bw, isub(b, a))
        else let
            val left_amt = isub(SUBPIX_SCALE, imod(a, SUBPIX_SCALE))
            val right_amt = isub(b, imul(px1, SUBPIX_SCALE))
            val mid_cnt = airlock_int(isub(px1, iadd(px0, 1)))
            val () = add_cov_px(f, px0, bw, left_amt)
            val () =
                if mid_cnt > 0 then
                    fill_mid_cov(mid_cnt, f, iadd(px0, 1), bw)
                else
                    ()
        in
            add_cov_px(f, px1, bw, right_amt)
        end
    end else
        ()
end

(* left crossings remain from index i on: 2i and 2i+1 stay inside the crossing words. *)
fun wind_sub_walk{k,i:nat | i + k <= 250}{w:nat | w <= 1024} .<k>. (
    left: int(k),
    f: !Font,
    bw: int(w),
    i: int(i),
    w: int,
    prev: int
): void =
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
        wind_sub_walk(left - 1, f, bw, i + 1, iadd(w, d), x)
    end

fun zero_row_cov{n,i:nat | i + n <= COVERAGE_CAP} .<n>. (left: int(n), f: !Font, px: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = cov_set(f, px, 0)
    in
        zero_row_cov(left - 1, f, px + 1)
    end

fun scan_sub_lines{n:nat}{w:nat | w <= 1024}{ne:nat | ne <= EDGE_CAP} .<n>. (
    left: int(n),
    f: !Font,
    bw: int(w),
    py: int,
    sy: int,
    ne: int(ne)
): void =
    if left = 0 then
        ()
    else let
        val y_sub = iadd(imul(py, SUBPIX_SCALE), iadd(imul(sy, 4), 2))
        val nc = collect_walk(ne, f, y_sub, 0, 0)
        val () = cross_sort(f, nc)
        val () = wind_sub_walk(nc, f, bw, 0, 0, 0)
    in
        scan_sub_lines(left - 1, f, bw, py, iadd(sy, 1), ne)
    end

fun cov_to_alpha(f: !Font, cov_val: int): int = let
    val a0 = imin(255, idiv(iadd(imul(cov_val, 255), 32), 64))
in
    if ile(font_get_px(f), 18) andalso igt(a0, 0) then
        imin(255, iadd(a0, idiv(imul(a0, isub(255, a0)), 640)))
    else
        a0
end

(* The glyph box [x0, x0+w) x [y0, y0+h) was proven inside the 1024 x 1024 atlas by
   raster_scan_to_atlas, so every atlas coordinate below is proven. *)
fun emit_row_to_atlas
    {n,px:nat}
    {x0,y0,py,w:nat | px + n <= w; x0 + w <= 1024; y0 + py < 1024; w <= 1024}
    .<n>.
(left: int(n), f: !Font, x0: int(x0), y0: int(y0), py: int(py), px: int(px), w: int(w)): void =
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
): void =
    if left = 0 then
        ()
    else let
        val () = zero_row_cov(bw, f, 0)
        val () = scan_sub_lines(4, f, bw, py, 0, ne)
        val () = emit_row_to_atlas(bw, f, x0, y0, py, 0, bw)
    in
        scan_atlas_rows(left - 1, f, x0, y0, bw, bh, py + 1, ne)
    end

(* One check per glyph: a box that leaves the atlas is rejected (nothing is drawn). *)
implement raster_scan_to_atlas(f, x0, y0, bw, bh) = let
    val x = airlock_int(x0)
    and y = airlock_int(y0)
    and w = airlock_int(bw)
    and h = airlock_int(bh)
in
    if x < 0 then
        ()
    else if y < 0 then
        ()
    else if w <= 0 then
        ()
    else if h <= 0 then
        ()
    else if x + w > 1024 then
        ()
    else if y + h > 1024 then
        ()
    else
        scan_atlas_rows(h, f, x, y, w, h, 0, font_get_edge_count(f))
end
