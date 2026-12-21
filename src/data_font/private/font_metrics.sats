(* Private capability contract: Font size and line metric configuration. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/raster/font_gray.sats"

fun store_ttf_metrics(f: !Font):<1> void
(* The scale of the installed face at the current size: FT_DivFix(64 px, units per em), 1 unit per
   em when the face states none (FreeType's x_scale = y_scale for an integer size, tt_size_reset). *)
fun font_scale26(f: !Font):<1> FtScale
(* A glyph advance in pixels: the advance in font units times the size over the units per em (1 when the
   face states none), rounded half up in integers. *)
fun glyph_advance_px(f: !Font, adv: SfntAdvance):<1> GlyphAdvance
