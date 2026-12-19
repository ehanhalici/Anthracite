(* Private capability contract: Font size and line metric configuration. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

fun store_ttf_metrics(f: !Font):<1> void
fun scale_of(f: !Font):<1> double
(* A glyph advance in pixels: the advance in font units times the size over the units per em (1 when the
   face states none), rounded half up in integers. *)
fun glyph_advance_px(f: !Font, adv: SfntAdvance):<1> GlyphAdvance
