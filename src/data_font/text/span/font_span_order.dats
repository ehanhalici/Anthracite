#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_text/bidi/bidi_line.sats"
staload "data_font/text/span/private/font_span_order.sats"

(* Tables of at least n flags (n words), one spare byte when n is 0, zeroed by the allocator. *)
fun flag_table{n:nat}(n: int(n)): [c:nat | n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(n)

fun words{n:nat | 4 * n <= SZ_MAX}(n: int(n)): [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

implement font_span_word_table(n) = let
    val table = words(n)
    val capacity = bufn_capacity(table)
in
    table
end

fun count_of{n:nat}(layout: !FontSpanLayoutOf(n)): int(n) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
in
    n
end

fun total_put{n:nat}(layout: !FontSpanLayoutOf(n), x: FontSpanWidth): void = let
    val+ @FontSpanLayout(analysis, spans, owners, rows, indices, count, total, dir) = layout
    val () = total := x
    prval () = fold@(layout)
in
    ()
end

fun walked{n,s,c,d,t:nat | 4 * s <= c; c <= SZ_MAX; n <= d}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrderOf(t),
    map: !BufN(c),
    seen: !BufN(d),
    scalars: int(s)
): FontSpanOrderStateOf(n) = let
    val mapped = font_span_order_map(layout, map, seen, scalars)
in
    if mapped then
        font_span_order_walk(layout, visual, map, seen, scalars)
    else
        font_span_order_broken{n}(@{count = 0, x = 0, ok = true})
end

(* The total advance is parsed once (it is the sum of the part widths): a negative one rejects the layout. *)
fun total_fits{n:nat}(layout: !FontSpanLayoutOf(n), final: FontSpanOrderStateOf(n)): bool =
    if final.ok then let
        val x = airlock_int(final.x)
    in
        if x >= 0 then let
            val () = total_put(layout, x)
        in
            true
        end else let
            val () = println!("event=font_span_order status=rejected reason=negative_total_width")
        in
            false
        end
    end else
        false

fun ordered{n,s,t:nat | 4 * s <= SZ_MAX}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrderOf(t),
    scalars: int(s)
): bool = let
    val map = font_span_word_table(scalars)
    val seen = flag_table(count_of(layout))
    val initial = walked(layout, visual, map, seen, scalars)
    val final = font_span_order_tail(layout, seen, initial)
    val () = bufn_free(map)
    and () = bufn_free(seen)
in
    total_fits(layout, final)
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
