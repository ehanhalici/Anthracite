staload "foundation/arith.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_types.sats"

(* Source byte offset of the nearest hit, or 0 when no part answers the query. A miss is not reported separately. *)
fun font_span_hit{n:nat}(
    layout: !FontSpanLayoutOf(n),
    query: TextQuery
):<1> [o:nat | o <= I32_MAX] int(o)
