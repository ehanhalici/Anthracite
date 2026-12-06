#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "core_runtime/performance.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Character-to-raster dispatch. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_raster.sats"
staload "data_font/private/font_cache.sats"

fun raster_symbol(f: !Font, r: !Rend, cp: int, g: &gmet >> _): bool =
    if not(font_has_sy(f)) then
        false
    else let
        val () = swap_sy(f)
        val gid = cmap_gid(f, cp)
    in
        if igt(gid, 0) then let
            val () = raster_ttf(f, r, gid, g)
            val () = swap_sy(f)
        in
            true
        end else let
            val () = swap_sy(f)
        in
            false
        end
    end

fun raster_emoji(f: !Font, r: !Rend, cp: int, g: &gmet >> _): bool =
    if not(font_has_em(f)) then
        false
    else let
        val () = swap_em(f)
        val gid = cmap_gid(f, cp)
    in
        if igt(gid, 0) then let
            val () = raster_ttf(f, r, gid, g)
            val () = swap_em(f)
        in
            true
        end else let
            val () = swap_em(f)
        in
            false
        end
    end

fun raster_fallback(f: !Font, r: !Rend, cp: int, g: &gmet >> _): bool =
    if not(font_has_fb(f)) then
        false
    else let
        val () = swap_fb(f)
        val gid = cmap_gid(f, cp)
    in
        if igt(gid, 0) then let
            val () = raster_ttf(f, r, gid, g)
            val () = swap_fb(f)
        in
            true
        end else let
            val () = swap_fb(f)
        in
            false
        end
    end

(* Without an outline face there is nothing to draw: an empty half-em cell.
   A code point neither face maps draws the primary face's .notdef (glyph 0). *)
fun raster_empty(f: !Font, g: &gmet >> _): void =
    fill_g(g, font_get_px(f) / 2, 0, font_asc(f), 0, 0, 0, 0)

fun raster(f: !Font, r: !Rend, cp: int, g: &gmet >> _): void =
    if is_off(font_has_ttf(f)) then
        raster_empty(f, g)
    else let
        val gid = cmap_gid(f, cp)
    in
        if gid <= 0 then
            if raster_fallback(f, r, cp, g)
                orelse raster_symbol(f, r, cp, g)
                orelse raster_emoji(f, r, cp, g)
            then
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
        val t0 = performance_mark(rend_clock(r))
        val () = raster(f, r, cp, g)
        val () = cache_put(f, cp, g)
    in
        performance_mark_end(rend_clock(r), PERF_PHASE_FONT_GLYPH, t0)
    end
