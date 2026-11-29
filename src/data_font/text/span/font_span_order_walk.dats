#include "data_font/text/span/font_span_internal.hats"
staload "data_text/bidi/bidi_line.sats"
staload "data_font/text/span/private/font_span_order.sats"

fun order_put{n,c:nat | 4 * n <= c}(order: !BufN(c), n: int(n), at: int, value: int): bool = let
    val k = airlock_int(at)
in
    if k >= 0 then (
        if k < n then let
            val () = bufn_set32(order, k, value)
        in
            true
        end else
            false
    ) else
        false
end

(* The part is proven below the part count and its seen flag is a byte of the flag table. *)
fun append{n,i,d:nat | i < n; n <= d}(
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    index: int(i),
    state: FontSpanOrderState
): FontSpanOrderState =
    if not(state.ok) then
        state
    else if ine(bufn_get(seen, index), 0) then
        state
    else let
        val row = font_span_part_at(layout, index)
        val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
        val () = bufn_set(seen, index, 1)
        val stored = order_put(order, n, state.count, index)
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
    in
        @{count = iadd(state.count, 1), x = iadd(state.x, row.width), ok = stored}
    end

fun broken(state: FontSpanOrderState): FontSpanOrderState =
    @{count = state.count, x = state.x, ok = false}

(* A part named by the map word: parsed once against the part count; out of range is a broken order (ok=false). *)
fun placed_row{n,d:nat | n <= d}(
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    word: int,
    state: FontSpanOrderState,
    total: int(n)
): FontSpanOrderState = let
    val r = airlock_int(word)
in
    if r >= 0 then (
        if r < total then
            append(layout, seen, r, state)
        else
            broken(state)
    ) else
        broken(state)
end

(* A visual position names a scalar: parsed once against the scalar count. *)
fun mapped{n,s,c,d:nat | 4 * s <= c; n <= d}(
    layout: !FontSpanLayoutOf(n),
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s),
    scalar: int,
    state: FontSpanOrderState,
    total: int(n)
): FontSpanOrderState = let
    val k = airlock_int(scalar)
in
    if k >= 0 then (
        if k < scalars then
            placed_row(layout, seen, bufn_get32(map, k), state, total)
        else
            broken(state)
    ) else
        broken(state)
end

fun visual{m,n,s,c,d:nat | 4 * s <= c; n <= d} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    order: !BidiOrder,
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s),
    total: int(n),
    index: int,
    state: FontSpanOrderState
): FontSpanOrderState =
    if left = 0 then
        state
    else let
        val @(placed, scalar) = bidi_order_opt(order, index)
        val next =
            if placed then
                mapped(layout, map, seen, scalars, scalar, state, total)
            else
                broken(state)
    in
        visual(left - 1, layout, order, map, seen, scalars, total, iadd(index, 1), next)
    end

fun tail{m,n,i,d:nat | i + m <= n; n <= d} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    seen: !BufN(d),
    index: int(i),
    state: FontSpanOrderState
): FontSpanOrderState =
    if left = 0 then
        state
    else
        tail(left - 1, layout, seen, index + 1, append(layout, seen, index, state))

implement font_span_order_walk(layout, order, map, seen, scalars) = let
    val+ FontSpanLayout(a, items, runs, rows, unused, n, width, direction) = layout
in
    visual(
        bidi_order_count(order),
        layout,
        order,
        map,
        seen,
        scalars,
        n,
        0,
        @{count = 0, x = 0, ok = true}
    )
end

implement font_span_order_tail(layout, seen, state) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    tail(n, layout, seen, 0, state)
end
