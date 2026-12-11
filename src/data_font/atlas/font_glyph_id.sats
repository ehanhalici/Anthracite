staload "data_font/resources/font.sats"
staload "core_render/render.sats"

datatype FontGlyphFace =
      GlyphPrimaryFace
    | GlyphFallbackFace
    | GlyphSymbolFace
    | GlyphEmojiFace

datatype FontGlyphStatus =
      GlyphRasterReady
    | GlyphRasterUnavailable
    | GlyphRasterDomain

(* IDs belong to the selected face, not Unicode. Glyph 0 is a valid .notdef
   request; no cmap, legacy kerning or character fallback is applied here.
   The caller keeps face and size fixed while consuming atlas coordinates. A strong weight reads
   the emboldened variant of the glyph, cached apart from the regular one. *)
fun font_glyph_id(
    f: !Font,
    r: !Rend,
    face: FontGlyphFace,
    weight: TextWeight,
    glyph: int,
    g: &gmet >> _
): FontGlyphStatus
