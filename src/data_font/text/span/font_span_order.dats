#include "data_font/text/span/font_span_internal.hats"
staload "data_text/bidi/bidi_line.sats"
staload "data_font/text/span/private/font_span_order.sats"

(* Tables of at least n flags (n words), one spare byte when n is 0, zeroed by the allocator. *)
fun flag_table{n:nat}(n: int(n)): [c:nat | n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(n)

fun word_table{n:nat}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

fun count_of{n:nat}(layout: !FontSpanLayoutOf(n)): int(n) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
in
    n
end

fun total_put{n:nat}(layout: !FontSpanLayoutOf(n), x: int): void = let
    val+ @FontSpanLayout(analysis, spans, owners, rows, indices, count, total, dir) = layout
    val () = total := x
    prval () = fold@(layout)
in
    ()
end

fun walked{n,s,c,d:nat | 4 * s <= c; n <= d}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrder,
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s)
): FontSpanOrderState = let
    val mapped = font_span_order_map(layout, map, seen, scalars)
in
    if mapped then
        font_span_order_walk(layout, visual, map, seen, scalars)
    else
        @{count = 0, x = 0, ok = false}
end

fun ordered{n,s:nat}(layout: !FontSpanLayoutOf(n), visual: !BidiOrder, scalars: int(s)): bool = let
    val map = word_table(scalars)
    val seen = flag_table(count_of(layout))
    val initial = walked(layout, visual, map, seen, scalars)
    val final = font_span_order_tail(layout, seen, initial)
    val () = bufn_free(map)
    and () = bufn_free(seen)
    val fits = final.ok andalso final.x >= 0
    val () =
        if final.ok andalso not(fits) then
            println!("event=font_span_order status=rejected reason=negative_total_width")
        else
            ()
    val () = if fits then total_put(layout, final.x) else ()
in
    fits
end

implement font_span_order(assets, layout) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
    val+ NativeTextAnalysis(text, doc, scripts, breaks, graphemes, source_length) = a
    val+ NativeTextAssets(aux, words, lines, east) = assets
    val+ NativeTextAux(base, s, b, br, mirrors) = aux
in
    case+ bidi_document_line(doc, b, text, 0, scalar_count(text)) of
    | ~LineRejected() => false
    | ~LineOrdered(visual) => let
            val result = ordered(layout, visual, scalar_count(text))
            val () = bidi_order_dispose(visual)
        in
            result
        end
end
