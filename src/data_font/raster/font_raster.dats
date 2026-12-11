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

(* TrueType glyph rasterization orchestration. *)
staload "data_font/private/font_geometry.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_scan.sats"
staload "data_font/private/font_atlas.sats"
staload "data_font/private/font_math.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/raster/private/font_outline_compound.sats"
staload "data_font/raster/private/font_outline_cff.sats"
staload "data_font/raster/private/font_embolden.sats"
staload "data_font/private/font_metrics.sats"
staload "data_font/private/font_raster.sats"

(* The box of the decoded outline in font units. *)
typedef OutlineBox = @{
    minx = int,
    miny = int,
    maxx = int,
    maxy = int
}

fun outline_box(f: !Font, npts: PointCount): OutlineBox = let
    var minx: int = pt_x(f, 0)
    var miny: int = pt_y(f, 0)
    var maxx: int = minx
    var maxy: int = miny
    val () = bbox(f, npts, minx, miny, maxx, maxy)
in
    @{minx = minx, miny = miny, maxx = maxx, maxy = maxy}
end

(* The whole pixels by which ink d font units past an edge of the regular box reaches beyond it
   (none for ink inside it). *)
fun pixels_past(d: double, sc1: double): double = if d > 0.0 then ~n_floor(~(d * sc1)) else 0.0

(* Where the glyph's box starts: the origin (x, y) in font units its edges are measured from, and
   the whole pixels (left, up) it lies left of and above the regular glyph's box. *)
typedef BoxOrigin = @{
    x = double,
    y = double,
    left = double,
    up = double
}

(* The regular box (ref) fixes the sub-pixel phase of the glyph: the pixel grid falls on the outline
   where it falls for the regular glyph. A grown outline (ink) keeps that phase and starts whole
   pixels further left and up, so the strong ink is the regular ink widened on both sides, centred
   on it, never moved by a different rounding of its own box; a regular glyph's origin is its box
   corner, as before. *)
fun box_origin(ref: OutlineBox, ink: OutlineBox, sc1: double): BoxOrigin = let
    val left = pixels_past(n_i2d(ref.minx) - n_i2d(ink.minx), sc1)
    val up = pixels_past(n_i2d(ink.maxy) - n_i2d(ref.maxy), sc1)
in
    @{x = n_i2d(ref.minx) - left / sc1, y = n_i2d(ref.maxy) + up / sc1, left = left, up = up}
end

(* The box of the outline at the weight: a strong outline grows by the stroke after the regular box
   (ref) is taken, so the glyph box (bw, bh, bx, top) holds the grown ink; the advance stays the
   face's. *)
fun weighed_box(f: !Font, weight: TextWeight, npts: PointCount, ref: OutlineBox): OutlineBox =
    case+ weight of
    | WeightRegular() => ref
    | WeightStrong() => let
            val () = outline_embolden(f)
        in
            outline_box(f, npts)
        end

fun ttf_glyph_bitmap(
    f: !Font,
    r: !Rend,
    sc1: double,
    ax: GlyphAdvance,
    npts: PointCount,
    weight: TextWeight,
    g: &gmet >> _
): void = let
    val ref = outline_box(f, npts)
    val ink = weighed_box(f, weight, npts, ref)
    val o = box_origin(ref, ink, sc1)
    val bw = glyph_box_side((n_i2d(ink.maxx) - o.x) * sc1)
    val bh = glyph_box_side((o.y - n_i2d(ink.miny)) * sc1)
    val nends = font_get_contour_count(f)
    val () =
        if font_outline_is_cff(f) then
            cff_contours(f, nends, o.x, o.y, sc1 * 16.0)
        else
            contours(f, nends, o.x, o.y, sc1 * 16.0)
    val slot = reserve(f, r, bw, bh)
    val () = raster_scan_to_atlas(f, slot.x, slot.y, bw, bh)
    val () = upload(f, r, slot.x, slot.y, bw, bh)
    val top = iround(n_i2d(ref.maxy) * sc1 + o.up)
    val bx = iround(n_i2d(ref.minx) * sc1 - o.left)
in
    fill_g(g, ax, bx, top, bw, bh, slot.x, slot.y)
end

fun raster_outline{g:nat}(
    f: !Font,
    r: !Rend,
    weight: TextWeight,
    gid: int(g),
    g: &gmet >> _
): void = let
    val () =
        if font_outline_is_cff(f) then
            load_cff_outline(f, gid)
        else
            load_ttf_outline(f, gid)
    val ax = glyph_advance_px(f, hmtx_adv(f, gid))
    val sc1 = scale_of(f)
    val npts = font_get_point_count(f)
in
    if npts <= 0 then
        fill_g(g, ax, 0, 0, 0, 0, 0, 0)
    else
        ttf_glyph_bitmap(f, r, sc1, ax, npts, weight, g)
end

(* The glyph id is a proven natural from the cmap (or the checked atlas key): the outline path reads it as is. *)
implement raster_ttf(f, r, gid, g) = raster_outline(f, r, WeightRegular(), gid, g)

implement raster_glyph(f, r, weight, gid, g) = raster_outline(f, r, weight, gid, g)
