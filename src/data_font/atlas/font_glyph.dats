#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
#ifdef ANTHRACITE_PHASE_PROBE
#then
staload "core_runtime/performance.sats"
#endif
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"

(* Character-to-raster dispatch. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_raster.sats"
staload "data_font/private/font_cache.sats"

fn side_held(f: !Font, face: SideFace):<1> bool =
    case+ face of
    | SideFallback() => font_has_fb(f)
    | SideSymbol() => font_has_sy(f)
    | SideEmoji() => font_has_em(f)

fn side_swap(f: !Font, face: SideFace):<1> void =
    case+ face of
    | SideFallback() => swap_fb(f)
    | SideSymbol() => swap_sy(f)
    | SideEmoji() => swap_em(f)

(* Draws cp in a face beside the primary; false when the face is not held or does not map cp. *)
fn raster_side(f: !Font, r: !Rend, face: SideFace, cp: PropertyScalar, g: &gmet >> _):<1> bool =
    if not(side_held(f, face)) then
        false
    else let
        val () = side_swap(f, face)
        val gid = cmap_gid(f, cp)
        val mapped = gid > 0
        val () = if mapped then raster_ttf(f, r, gid, g) else ()
        val () = side_swap(f, face)
    in
        mapped
    end

(* Without an outline face there is nothing to draw: an empty half-em cell.
   A code point neither face maps draws the primary face's .notdef (glyph 0). *)
fn raster_empty(f: !Font, g: &gmet >> _):<1> void =
    fill_g(g, font_get_px(f) / 2, 0, font_asc(f), 0, 0, 0, 0)

fn raster(f: !Font, r: !Rend, cp: PropertyScalar, g: &gmet >> _):<1> void =
    if is_off(font_has_ttf(f)) then
        raster_empty(f, g)
    else let
        val gid = cmap_gid(f, cp)
    in
        if gid <= 0 then
            if raster_side(f, r, SideFallback(), cp, g) then
                ()
            else if raster_side(f, r, SideSymbol(), cp, g) then
                ()
            else if raster_side(f, r, SideEmoji(), cp, g) then
                ()
            else if cp = CHAR_SPACE orelse cp = CHAR_TAB then
                raster_empty(f, g)
            else
                raster_ttf(f, r, 0, g)
        else
            raster_ttf(f, r, gid, g)
    end

implement font_glyph(f, r, cp, g) =
    if cache_get(f, cp, g) = 1 then
        ()
    else let
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val t0 = performance_mark()
#endif
        val () = raster(f, r, cp, g)
        val () = cache_put(f, cp, g)
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val () = performance_mark_end(PERF_PHASE_FONT_GLYPH, t0)
#endif
    in
        ()
    end
