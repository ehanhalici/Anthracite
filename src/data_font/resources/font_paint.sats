staload "data_font/resources/font.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "core_render/render.sats"

(* The source offsets a paint covers. *)
typedef TextRange = @{
    start = Nat,
    finish = Nat
}

(* The height of a painted selection or rule band in pixels; 0 is the row's own height. At most
   2^30, like a window place (doc_pixel.sats). *)
stadef PAINT_HEIGHT_MAX = 1073741824
typedef PaintHeight = [h:nat | h <= PAINT_HEIGHT_MAX] int(h)

(* The style of a run (FaceStyle, data_font/resources/font.sats) picks the glyph variant it is
   drawn with, in one pass; advances and layout do not change. *)
typedef TextPaint = @{
    selection = bool,
    range = TextRange,
    height = PaintHeight,
    style = FaceStyle
}

macdef PaintGlyphs(range) = @{
    selection = false,
    range = ,(range),
    height = 0,
    style = FaceRegular()
}
(* Every glyph of the layout, no selection: the whole of the source (a glyph's source start is a Nat below it). *)
macdef PaintWhole = PaintGlyphs(@{start = 0, finish = 2147483647})
macdef PaintGlyphsOf(range, style) = @{
    selection = false,
    range = ,(range),
    height = 0,
    style = ,(style)
}
macdef PaintSelection(range, height) = @{
    selection = true,
    range = ,(range),
    height = ,(height),
    style = FaceRegular()
}
