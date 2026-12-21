staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_text/unicode/unicode_property.sats"

fun font_glyph(f: !Font, r: !Rend, cp: PropertyScalar, g: &gmet >> _):<1> void
