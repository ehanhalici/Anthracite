staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/text/span/font_span_types.sats"

fun font_span_paint{n:nat}(
    f: !Font,
    r: !Rend,
    layout: !FontSpanLayoutOf(n),
    paint: TextPaint,
    x: double,
    y: double,
    color: uint
):<1> FontRunStatus
