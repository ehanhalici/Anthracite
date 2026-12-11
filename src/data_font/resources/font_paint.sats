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

(* How heavy a glyph run looks. A strong run is drawn twice, the second time one pixel to the
   right (synthetic emboldening, independent of the face); advances and layout do not change.
   Nullary constructors only: the weight is an unboxed word inside the paint record. *)
datatype TextWeight =
      WeightRegular
    | WeightStrong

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
