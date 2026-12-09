#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_text/bidi/bidi_line.sats"
staload "data_font/text/span/private/font_span_order.sats"

implement font_span_order_broken{n}(state) = @{count = state.count, x = state.x, ok = false}

(* The part is proven below the part count and its seen flag is a byte of the flag table. A part met twice leaves the
   state alone. A part that finds the order table full (count = n) breaks the order, and the table stays as it is.
   The running advance is a width: a part that would take it past one breaks the order (the fill already refused a
   line whose parts add up to more, so no accepted fill reaches it). *)
fun append{n,i,d:nat | i < n; n <= d}(
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    index: int(i),
    state: FontSpanOrderStateOf(n)
): FontSpanOrderStateOf(n) =
    if not(state.ok) then
        state
    else if ine(bufn_get(seen, index), 0) then
        state
    else let
        val row = font_span_part_at(layout, index)
        val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
        val k = state.count
        val flag = state.ok
        val () = bufn_set(seen, index, 1)
        val placed: FontSpanPart = @{
            kind = row.kind,
            start = row.start,
            finish = row.finish,
            sourceStart = row.sourceStart,
            sourceEnd = row.sourceEnd,
            level = row.level,
            width = row.width,
            x = state.x
        }
        val () = font_span_set_part_at(layout, index, placed)
        val x = state.x + row.width
    in
        if x > SPAN_WIDTH_MAX_VALUE then
            font_span_order_broken{n}(state)
        else if k < n then let
            val () = bufn_set32(order, k, index)
        in
            @{count = k + 1, x = x, ok = flag}
        end else
            font_span_order_broken{n}(@{count = k, x = x, ok = flag})
    end

(* A part named by the map word: a word of the order table is an I32, parsed once against the part count; out of
   range is a broken order. *)
fun placed_row{n,d:nat | n <= d}(
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    word: I32,
    state: FontSpanOrderStateOf(n),
    total: int(n)
): FontSpanOrderStateOf(n) =
    if word >= 0 then (
        if word < total then
            append(layout, seen, word, state)
        else
            font_span_order_broken{n}(state)
    ) else
        font_span_order_broken{n}(state)

(* A visual position names a scalar: a natural number, parsed once against the scalar count. *)
fun mapped{n,s,c,d:nat | 4 * s <= c; n <= d}(
    layout: !FontSpanLayoutOf(n),
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s),
    scalar: [k:nat] int(k),
    state: FontSpanOrderStateOf(n),
    total: int(n)
): FontSpanOrderStateOf(n) =
    if scalar < scalars then
        placed_row(layout, seen, bufn_get32(map, scalar), state, total)
    else
        font_span_order_broken{n}(state)

(* The visual positions 0 .. t-1, counted down: the position read is t - left, below t while left is not 0. *)
fun visual{m,t,n,s,c,d:nat | m <= t; 4 * s <= c; n <= d} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    order: !BidiOrderOf(t),
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s),
    total: int(n),
    count: int(t),
    state: FontSpanOrderStateOf(n)
): FontSpanOrderStateOf(n) =
    if left = 0 then
        state
    else
        visual(
            left - 1,
            layout,
            order,
            map,
            seen,
            scalars,
            total,
            count,
            mapped(layout, map, seen, scalars, bidi_order_at(order, count - left), state, total)
        )

(* The parts in logical order, counted down: the part read is n - left. *)
fun tail{m,n,d:nat | m <= n; n <= d} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    total: int(n),
    state: FontSpanOrderStateOf(n)
): FontSpanOrderStateOf(n) =
    if left = 0 then
        state
    else
        tail(left - 1, layout, seen, total, append(layout, seen, total - left, state))

implement font_span_order_walk(layout, order, map, seen, scalars) = let
    val+ FontSpanLayout(a, items, runs, rows, unused, n, width, direction) = layout
    val count = bidi_order_count(order)
in
    visual(count, layout, order, map, seen, scalars, n, count, @{count = 0, x = 0, ok = true})
end

implement font_span_order_tail(layout, seen, state) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    tail(n, layout, seen, n, state)
end
