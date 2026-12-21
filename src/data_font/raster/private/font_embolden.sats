(* Private capability contract: synthetic emboldening of a decoded outline. *)
staload "data_font/resources/font.sats"
staload "data_font/raster/font_gray.sats"

(* The strength of FreeType's FT_GlyphSlot_Embolden at a size of px pixels, in 26.6: px * 0x0AAA /
   1024, an em over 24 (FT_GlyphSlot_AdjustWeight: x_ppem * xdelta / 1024): 0.66 px at 16 px. *)
typedef BoldStrength = [s:nat | s <= 255] int(s)

fun bold_strength26(px: FontPx):<> BoldStrength

(* FT_GlyphSlot_Embolden of the loaded outline: FT_Outline_EmboldenXY by the strength of the current
   size, horizontally and vertically: each point moves by half the strength plus its share of the
   bisector of its two edges, on the side the orientation of the whole outline gives (counters
   shrink, outer contours grow, the ink grows right and up as in FreeType). An outline without
   area or with a contour end outside its points is left as it is. The advance comes back with
   the strength added unless it is 0 (FT_GlyphSlot_AdjustWeight adds it whether the outline could
   be emboldened or not). *)
fun outline_embolden(f: !Font, advance: Advance26):<1> WeighedAdvance26
