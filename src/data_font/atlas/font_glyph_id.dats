#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/private/font_raster.sats"

fn reset(g: &gmet >> _):<!wrt> void =
    g := @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off()}

(* The face installed while a glyph is drawn: the primary itself, or a face swapped into its
   place and swapped back after. *)
datatype FaceSwap =
      SwapNone
    | SwapFallback
    | SwapSymbol
    | SwapEmoji
    | SwapStrong
    | SwapItalic
    | SwapLight

fun swap(f: !Font, face: FaceSwap):<1> void =
    case+ face of
    | SwapNone() => ()
    | SwapFallback() => swap_fb(f)
    | SwapSymbol() => swap_sy(f)
    | SwapEmoji() => swap_em(f)
    | SwapStrong() => swap_style(f, StyleFaceStrong())
    | SwapItalic() => swap_style(f, StyleFaceItalic())
    | SwapLight() => swap_style(f, StyleFaceLight())

fn style_swap(face: StyleFace):<> FaceSwap =
    case+ face of
    | StyleFaceStrong() => SwapStrong()
    | StyleFaceItalic() => SwapItalic()
    | StyleFaceLight() => SwapLight()

(* How a glyph of some style is read: the face it is drawn in, the style it is cached under
   and how its outline is drawn. *)
typedef Reading = @{
    face = FaceSwap,
    key = FaceStyle,
    draw = OutlineDraw
}

(* A face with no face of the style: a strong glyph is emboldened, an italic or light one is the
   regular glyph (and its cache entry). *)
fn synthetic(face: FaceSwap, style: FaceStyle):<> Reading =
    case+ style of
    | FaceRegular() => @{face = face, key = FaceRegular(), draw = OutlineAsIs()}
    | FaceStrong() => @{face = face, key = FaceStrong(), draw = OutlineEmboldened()}
    | FaceItalic() => @{face = face, key = FaceRegular(), draw = OutlineAsIs()}
    | FaceLight() => @{face = face, key = FaceRegular(), draw = OutlineAsIs()}

(* A primary glyph of a style with a loaded style face takes that face's outline of the same id. *)
fn styled(f: !Font, face: StyleFace, style: FaceStyle):<1> Reading =
    if font_has_style_face(f, face) then
        @{face = style_swap(face), key = style, draw = OutlineAsIs()}
    else
        synthetic(SwapNone(), style)

fn primary_reading(f: !Font, style: FaceStyle):<1> Reading =
    case+ style of
    | FaceRegular() => synthetic(SwapNone(), style)
    | FaceStrong() => styled(f, StyleFaceStrong(), style)
    | FaceItalic() => styled(f, StyleFaceItalic(), style)
    | FaceLight() => styled(f, StyleFaceLight(), style)

(* The cached glyph, else the one drawn now in the reading's face and cached. *)
fn cached(
    f: !Font,
    r: !Rend,
    kind: FontCacheKind,
    reading: Reading,
    glyph: Nat,
    g: &gmet >> _
):<1> FontGlyphStatus = let
    val key: FontCacheKey = @{
        kind = kind,
        value = glyph,
        ppem = font_get_px(f),
        style = reading.key
    }
    val () =
        if cache_get_key(f, key, g) = 1 then
            ()
        else let
            val () = swap(f, reading.face)
            val () = raster_glyph(f, r, reading.draw, glyph, g)
            val () = cache_put_key(f, key, g)
        in
            swap(f, reading.face)
        end
in
    GlyphRasterReady()
end

(* A glyph id is a natural below the face's glyph count, or no glyph of that face. A style face
   has the primary's glyph count (font_use_style_face). *)
fn primary{i:int}(
    f: !Font,
    r: !Rend,
    style: FaceStyle,
    glyph: int(i),
    g: &gmet >> _
):<1> FontGlyphStatus =
    if glyph < 0 then
        GlyphRasterDomain()
    else if ige(glyph, font_get_glyph_count(f)) then
        GlyphRasterDomain()
    else
        cached(f, r, CachePrimaryGlyph(), primary_reading(f, style), glyph, g)

fn fallback{i:int}(
    f: !Font,
    r: !Rend,
    style: FaceStyle,
    glyph: int(i),
    g: &gmet >> _
):<1> FontGlyphStatus =
    if not(font_has_fb(f)) then
        GlyphRasterUnavailable()
    else if glyph < 0 then
        GlyphRasterDomain()
    else if ige(glyph, font_get_fallback_glyph_count(f)) then
        GlyphRasterDomain()
    else
        cached(f, r, CacheFallbackGlyph(), synthetic(SwapFallback(), style), glyph, g)

fn symbol{i:int}(
    f: !Font,
    r: !Rend,
    style: FaceStyle,
    glyph: int(i),
    g: &gmet >> _
):<1> FontGlyphStatus =
    if not(font_has_sy(f)) then
        GlyphRasterUnavailable()
    else if glyph < 0 then
        GlyphRasterDomain()
    else if ige(glyph, font_get_symbol_glyph_count(f)) then
        GlyphRasterDomain()
    else
        cached(f, r, CacheSymbolGlyph(), synthetic(SwapSymbol(), style), glyph, g)

fn emoji{i:int}(
    f: !Font,
    r: !Rend,
    style: FaceStyle,
    glyph: int(i),
    g: &gmet >> _
):<1> FontGlyphStatus =
    if not(font_has_em(f)) then
        GlyphRasterUnavailable()
    else if glyph < 0 then
        GlyphRasterDomain()
    else if ige(glyph, font_get_emoji_glyph_count(f)) then
        GlyphRasterDomain()
    else
        cached(f, r, CacheEmojiGlyph(), synthetic(SwapEmoji(), style), glyph, g)

(* The one place the caller's plain glyph id is read as an indexed int, once as a 32-bit int. *)
implement font_glyph_id(f, r, face, style, glyph, g) = let
    val () = reset(g)
    val id = int_of_llint(llint_of_any_int(glyph))
in
    case+ face of
    | GlyphPrimaryFace() =>
        if is_off(font_has_ttf(f)) then
            GlyphRasterUnavailable()
        else
            primary(f, r, style, id, g)
    | GlyphFallbackFace() => fallback(f, r, style, id, g)
    | GlyphSymbolFace() => symbol(f, r, style, id, g)
    | GlyphEmojiFace() => emoji(f, r, style, id, g)
end
