(* Private capability contract: Font size and line metric configuration. *)
staload "mem.sats"
staload "flag.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/raster/font_gray.sats"

fun store_ttf_metrics(f: !Font):<1> void

(* The size the ink is made at, in 26.6 pixels of the screen: 64 px where the screen is as fine as the program. Never past
   the largest size there is: a glyph larger than that is drawn enlarged. *)
typedef InkSize = [n:nat | n <= 6144] int(n)

fun font_ink_size(f: !Font):<> InkSize
(* How wide a pixel of the ink is in pixels of the program: 1 where the screen is as fine. *)
fun font_ink_pixel(f: !Font):<> double
(* The scale of the installed face at the ink's size: FT_DivFix(ink size, units per em), 1 unit per
   em when the face states none (FreeType's x_scale = y_scale for an integer size, tt_size_reset). *)
fun font_scale26(f: !Font):<1> FtScale
(* A glyph advance in whole pixels: FreeType's 26.6 advance rounded as FT_PIX_ROUND, (a + 32) / 64. *)
fun glyph_advance_px(adv: WeighedAdvance26):<> GlyphAdvance
(* The same of an advance at the ink's size, in pixels of the program. *)
fun ink_advance_px(f: !Font, adv: WeighedAdvance26):<> GlyphAdvance
