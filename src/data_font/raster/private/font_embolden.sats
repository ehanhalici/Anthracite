(* Private capability contract: synthetic emboldening of a decoded outline. *)
staload "data_font/resources/font.sats"

(* The stroke a strong glyph is widened by, in pixels, at a size of px pixels: an em over 24 (the
   strength of FreeType's FT_GlyphSlot_Embolden, 0.67 px at 16 px), at least half a pixel so that
   small text still reads bold, at most 3 pixels so that large text does not blot. *)
fun bold_strength_px(px: FontPx):<1> double

(* Grows every contour of the decoded outline (the points of the last load_*_outline) outward by half
   the stroke of the current size, horizontally and vertically, in the spirit of FreeType's
   FT_Outline_EmboldenXY: each point moves along the bisector of the outward normals of its two edges,
   the side chosen by the orientation of the whole outline (so counters shrink while outer contours
   grow), with no translation: the ink widens on both sides and stays centred on the regular glyph.
   An outline without area (or a face without a scale) is left as it is. Points, flags and contour
   ends keep their places; only coordinates change. *)
fun outline_embolden(f: !Font):<1> void
