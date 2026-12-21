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

(* Glyph rasterization orchestration: the outline loaded at the size in 26.6, its pixel box and
   coverage as FreeType's unhinted grey renderer makes them (FT_LOAD_NO_HINTING,
   FT_RENDER_MODE_NORMAL). *)
staload "data_font/raster/font_gray.sats"
staload "data_font/raster/font_decompose.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_atlas.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/raster/private/font_outline_compound.sats"
staload "data_font/raster/private/font_outline_cff.sats"
staload "data_font/raster/private/font_embolden.sats"
staload "data_font/private/font_metrics.sats"
staload "data_font/private/font_raster.sats"

fn load_outline{g:nat}(f: !Font, gid: int(g), scale: FtScale):<1> void =
    if font_outline_is_cff(f) then
        load_cff_outline(f, gid, scale)
    else
        load_ttf_outline(f, gid, scale)

fn weigh_outline(f: !Font, draw: OutlineDraw):<1> void =
    case+ draw of
    | OutlineAsIs() => ()
    | OutlineEmboldened() => outline_embolden(f)

(* An atlas cell is at least 2 pixels on a side. *)
fn atlas_side{v:pos | v <= GRAY_SIDE_MAX}(
    v: int(v)
):<> [s:int | 2 <= s; s <= GRAY_SIDE_MAX; v <= s] int(s) = if v < 2 then 2 else v

(* The glyph's bitmap in the atlas: its box w x h with the box's left column and top row as the
   bearings (bitmap_left, bitmap_top); a box without area has no bitmap, as in FreeType. *)
fn glyph_bitmap(f: !Font, r: !Rend, ax: GlyphAdvance, box: PixelBox, g: &gmet >> _):<1> void = let
    val w = box.w
    val h = box.h
in
    if w < 1 then
        fill_g(g, ax, 0, 0, 0, 0, 0, 0)
    else if h < 1 then
        fill_g(g, ax, 0, 0, 0, 0, 0, 0)
    else let
        val slot = reserve(f, r, atlas_side(w), atlas_side(h))
        val () = font_outline_draw(f, box, slot.x, slot.y, w, h)
        val () = upload(f, r, slot.x, slot.y, w, h)
    in
        fill_g(g, ax, box.left, box.top, w, h, slot.x, slot.y)
    end
end

fn raster_outline{g:nat}(
    f: !Font,
    r: !Rend,
    draw: OutlineDraw,
    gid: int(g),
    g: &gmet >> _
):<1> void = let
    val () = load_outline(f, gid, font_scale26(f))
    val metrics = hmtx_metrics(f, gid)
    val ax = glyph_advance_px(f, metrics.advance)
    val () = weigh_outline(f, draw)
in
    glyph_bitmap(f, r, ax, font_outline_box(f), g)
end

(* The glyph id is a proven natural from the cmap (or the checked atlas key): the outline path reads it as is. *)
implement raster_ttf(f, r, gid, g) = raster_outline(f, r, OutlineAsIs(), gid, g)

implement raster_glyph(f, r, draw, gid, g) = raster_outline(f, r, draw, gid, g)
