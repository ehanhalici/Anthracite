staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_text/unicode/unicode_scalar.sats"

fun font_glyph(f: !Font, r: !Rend, cp: UnicodeScalar, g: &gmet >> _):<1> void
