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

(* The weight of a run (TextWeight, data_font/resources/font.sats) picks the glyph variant it is
   drawn with, in one pass; advances and layout do not change. *)
typedef TextPaint = @{
    selection = bool,
    range = TextRange,
    height = int,
    weight = TextWeight
}

macdef PaintGlyphs(range) = @{
    selection = false,
    range = ,(range),
    height = 0,
    weight = WeightRegular()
}
(* Every glyph of the layout, no selection: the whole of the source (a glyph's source start is a Nat below it). *)
macdef PaintWhole = PaintGlyphs(@{start = 0, finish = 2147483647})
macdef PaintGlyphsOf(range, weight) = @{
    selection = false,
    range = ,(range),
    height = 0,
    weight = ,(weight)
}
macdef PaintSelection(range, height) = @{
    selection = true,
    range = ,(range),
    height = ,(height),
    weight = WeightRegular()
}
