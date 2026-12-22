staload "foundation/arith.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "core_render/render.sats"

datatype FontRunStatus =
      FontRunReady
    | FontRunFace
    | FontRunScale
    | FontRunOverflow
    | FontRunRaster
    | FontRunGraph

(* The advance of a run is an int: the measure refuses a run whose pen leaves the int range
   (FontRunOverflow). *)
typedef FontRunExtent = @{
    status = FontRunStatus,
    xAdvance = I32,
    yAdvance = I32
}

typedef FontRunBinding = @{
    face = FontGlyphFace,
    font = FaceIdRead
}

(* Frozen, scaled runs only. Coordinates/advances in the result are 26.6;
   x/baseline are device pixels. The caller keeps the exact face bytes fixed
   between shaping and drawing; font is that caller's face registry ID.
   No cmap lookup, extra kerning, normalization, BiDi or shaping occurs here. *)
fun font_run_measure(positioned: !GlyphPositioned(1)):<1> FontRunExtent
