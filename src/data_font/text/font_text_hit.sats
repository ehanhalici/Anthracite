staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span_types.sats"

(* A caret query answers the x position in pixels, a click query the source byte offset; both are sizes
   and there is no miss value (the nearest position always answers). *)
fun font_span_text_hit{n:nat}(
    f: !Font,
    layout: !FontSpanLayoutOf(n),
    query: TextQuery,
    length: Sz
):<1> [h:nat | h <= SZ_MAX] int(h)
