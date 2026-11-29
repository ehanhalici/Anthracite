#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/private/font_raster.sats"

(* A glyph id of the key (plain) is a natural below the face's glyph count, or no glyph of that face. *)
(* A flat record, not a box: this runs for every glyph drawn. *)
typedef GlyphChecked = @{
    found = bool,
    at = Nat
}

fun glyph_checked(glyph: int, count: int): GlyphChecked = let
    val g = airlock_int(glyph)
in
    if g < 0 then
        @{found = false, at = 0}
    else if ige(g, count) then
        @{found = false, at = 0}
    else
        @{found = true, at = g}
end

fun reset(g: &gmet >> _): void =
    g := @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off()}

fun fresh(f: !Font, r: !Rend, key: FontCacheKey, id: Nat, g: &gmet >> _): void = let
    val () = raster_ttf(f, r, id, g)
in
    cache_put_key(f, key, g)
end

fun primary(f: !Font, r: !Rend, glyph: int, g: &gmet >> _): FontGlyphStatus =
    case+ glyph_checked(glyph, font_get_glyph_count(f)) of
    | @{found = false, at = _} => GlyphRasterDomain()
    | @{found = true, at = id} => let
            val key: FontCacheKey = @{
                kind = CachePrimaryGlyph(),
                value = glyph,
                ppem = font_get_px(f)
            }
            val () =
                if cache_get_key(f, key, g) = 1 then
                    ()
                else
                    fresh(f, r, key, id, g)
        in
            GlyphRasterReady()
        end

fun fallback(f: !Font, r: !Rend, glyph: int, g: &gmet >> _): FontGlyphStatus =
    if not(font_has_fb(f)) then
        GlyphRasterUnavailable()
    else
        case+ glyph_checked(glyph, font_get_fallback_glyph_count(f)) of
        | @{found = false, at = _} => GlyphRasterDomain()
        | @{found = true, at = id} => let
                val key: FontCacheKey = @{
                    kind = CacheFallbackGlyph(),
                    value = glyph,
                    ppem = font_get_px(f)
                }
                val () =
                    if cache_get_key(f, key, g) = 1 then
                        ()
                    else let
                        val () = swap_fb(f)
                        val () = fresh(f, r, key, id, g)
                    in
                        swap_fb(f)
                    end
            in
                GlyphRasterReady()
            end

fun symbol(f: !Font, r: !Rend, glyph: int, g: &gmet >> _): FontGlyphStatus =
    if not(font_has_sy(f)) then
        GlyphRasterUnavailable()
    else
        case+ glyph_checked(glyph, font_get_symbol_glyph_count(f)) of
        | @{found = false, at = _} => GlyphRasterDomain()
        | @{found = true, at = id} => let
                val key: FontCacheKey = @{
                    kind = CacheSymbolGlyph(),
                    value = glyph,
                    ppem = font_get_px(f)
                }
                val () =
                    if cache_get_key(f, key, g) = 1 then
                        ()
                    else let
                        val () = swap_sy(f)
                        val () = fresh(f, r, key, id, g)
                    in
                        swap_sy(f)
                    end
            in
                GlyphRasterReady()
            end

fun emoji(f: !Font, r: !Rend, glyph: int, g: &gmet >> _): FontGlyphStatus =
    if not(font_has_em(f)) then
        GlyphRasterUnavailable()
    else
        case+ glyph_checked(glyph, font_get_emoji_glyph_count(f)) of
        | @{found = false, at = _} => GlyphRasterDomain()
        | @{found = true, at = id} => let
                val key: FontCacheKey = @{
                    kind = CacheEmojiGlyph(),
                    value = glyph,
                    ppem = font_get_px(f)
                }
                val () =
                    if cache_get_key(f, key, g) = 1 then
                        ()
                    else let
                        val () = swap_em(f)
                        val () = fresh(f, r, key, id, g)
                    in
                        swap_em(f)
                    end
            in
                GlyphRasterReady()
            end

implement font_glyph_id(f, r, face, glyph, g) = let
    val () = reset(g)
in
    case+ face of
    | GlyphPrimaryFace() =>
        if is_off(font_has_ttf(f)) then
            GlyphRasterUnavailable()
        else
            primary(f, r, glyph, g)
    | GlyphFallbackFace() => fallback(f, r, glyph, g)
    | GlyphSymbolFace() => symbol(f, r, glyph, g)
    | GlyphEmojiFace() => emoji(f, r, glyph, g)
end
