#include "share/atspre_staload.hats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"

(* A glyph below the first cannot be drawn. *)
fun wrong_glyph{g:neg}(
    f: !Font,
    r: !Rend,
    style: FaceStyle,
    glyph: int(g),
    m: &gmet >> _
): void = let
    val drawn = font_glyph_id(f, r, GlyphPrimaryFace(), style, glyph, m)
in
    ()
end
