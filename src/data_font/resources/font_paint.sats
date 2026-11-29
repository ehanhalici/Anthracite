staload "data_font/resources/font.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "core_render/render.sats"

typedef TextRange = @{
    start = int,
    finish = int
}

typedef TextPaint = @{
    selection = bool,
    range = TextRange,
    height = int
}

macdef PaintGlyphs(range) = @{selection = false, range = ,(range), height = 0}
macdef PaintSelection(range, height) = @{selection = true, range = ,(range), height = ,(height)}
