staload "mem.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_text/bidi/bidi_line.sats"
(* ok turns false when more parts than the order table holds are placed: the layout is then rejected. *)
typedef FontSpanOrderState = @{count=int,x=int,ok=bool}
fun font_span_order_map(layout: !FontSpanLayout,map: !Buf,seen: !Buf): void
fun font_span_order_walk(layout: !FontSpanLayout,visual: !BidiOrder,map: !Buf,seen: !Buf): FontSpanOrderState
fun font_span_order_tail(layout: !FontSpanLayout,seen: !Buf,state: FontSpanOrderState): FontSpanOrderState
