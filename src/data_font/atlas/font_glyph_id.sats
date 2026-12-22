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
   The caller keeps face and size fixed while consuming atlas coordinates. A styled primary
   glyph reads the same id of the loaded style face; without one (and on the other faces) a
   strong glyph reads the emboldened variant and an italic or light one the regular glyph. A
   glyph drawn otherwise than the regular one is cached apart from it. *)
fun font_glyph_id(
    f: !Font,
    r: !Rend,
    face: FontGlyphFace,
    style: FaceStyle,
    glyph: natLte(65535),
    g: &gmet >> _
):<1> FontGlyphStatus
