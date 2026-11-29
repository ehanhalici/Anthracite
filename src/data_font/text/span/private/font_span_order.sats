staload "mem.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_text/bidi/bidi_line.sats"

(* ok turns false when more parts than the order table holds are placed: the layout is then rejected. *)
typedef FontSpanOrderState = @{
    count = int,
    x = int,
    ok = bool
}

(* map holds one row word per scalar (4*s <= c bytes), seen one flag per part (n <= d). *)
fun font_span_order_map{n,s,c,d:nat | 4 * s <= c; n <= d}(
    layout: !FontSpanLayoutOf(n),
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s)
): bool
fun font_span_order_walk{n,s,c,d:nat | 4 * s <= c; n <= d}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrder,
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s)
): FontSpanOrderState
fun font_span_order_tail{n,d:nat | n <= d}(
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    state: FontSpanOrderState
): FontSpanOrderState
