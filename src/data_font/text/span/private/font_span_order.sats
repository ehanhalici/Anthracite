staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_text/bidi/bidi_line.sats"

(* The state of the walk that places the parts in visual order: count parts are stored in the order table (never more
   than the n parts it holds), x is the running advance, and ok is false once the order is broken (a visual position or
   map word that names no part, or more parts placed than the table holds, or a running advance wider than a width):
   the layout is then rejected. *)
typedef FontSpanOrderStateOf(n:int) = [b:bool][k:nat | k <= n] @{
    count = int(k),
    x = FontSpanAdvance,
    ok = bool(b)
}

(* The same state with ok turned false: the only place that writes it. *)
fun font_span_order_broken{n:nat}(state: FontSpanOrderStateOf(n)):<> FontSpanOrderStateOf(n)

(* map holds one row word per scalar (4*s <= c bytes), seen one flag per part (n <= d). *)
fun font_span_order_map{n,s,c,d:nat | 4 * s <= c; c <= SZ_MAX; n <= d}(
    layout: !FontSpanLayoutOf(n),
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s)
):<!wrt> bool
fun font_span_order_walk{n,s,c,d,t:nat | 4 * s <= c; n <= d}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrderOf(t),
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s)
):<1> FontSpanOrderStateOf(n)
fun font_span_order_tail{n,d:nat | n <= d}(
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    state: FontSpanOrderStateOf(n)
):<1> FontSpanOrderStateOf(n)
