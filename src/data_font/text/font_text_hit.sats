staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span_types.sats"

(* A caret query answers the x position in pixels, a click query the source byte offset; both are never negative
   and there is no miss value (the nearest position always answers). *)
fun font_span_text_hit{n:nat}(
    layout: !FontSpanLayoutOf(n),
    query: TextQuery,
    length: int
): [h:nat] int(h)
fun font_text_hit(f: !Font, b: !Buf, n: int, query: TextQuery): FontTextResult
