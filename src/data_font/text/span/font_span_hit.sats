staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_types.sats"
fun font_span_hit{n:nat}(layout: !FontSpanLayoutOf(n),query: TextQuery): int
