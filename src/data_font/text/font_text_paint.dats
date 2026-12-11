#include "data_font/private/font_text_internal.hats"
#include "data_font/text/font_text_pixels.hats"
#include "foundation/arith_strict.hats"
#include "data_font/text/font_text_frame.hats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/text/font_text_paint.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_font/text/private/font_text_dispatch.sats"

typedef FontTextPaintAt = @{
    paint = TextPaint,
    x = int,
    y = int,
    color = uint
}

implement font_text_frame$body<FontTextPixels,Rend,FontTextPaintAt> (f, cache, n, r, at) = let
    val+ FontTextCache(key, layout, px, tail) = cache
    val metrics = font_document_metrics(f)
    val baseline =
        if at.paint.selection then
            at.y
        else
            iadd(at.y, metrics.ascent)
    val status = font_span_paint(f, r, layout, at.paint, n_i2d(at.x), n_i2d(baseline), at.color)
in
    font_text_raster_pixels(status, pixels(font_span_width(layout)))
end

implement font_text_paint(f, r, b, n, paint, x, y, c) =
    font_text_frame<FontTextPixels,Rend,FontTextPaintAt>(
        f,
        b,
        n,
        r,
        @{paint = paint, x = x, y = y, color = c}
    )
