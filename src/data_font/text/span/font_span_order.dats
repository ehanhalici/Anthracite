#include "data_font/text/span/font_span_internal.hats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"
staload "data_text/bidi/bidi_line.sats"
staload "data_font/text/span/private/font_span_order.sats"

(* A table of at least n flags, one spare byte when n is 0, zeroed by the allocator. *)
fn flag_table{n:nat}(n: int(n)):<1> [c:nat | n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(n)

(* The first entry's witness is part 0, so a layout of no parts has the empty column. *)
implement font_span_order_table{n}(n) =
    if n > 0 then
        mem_array_make_elt<natLt(n)>(i2sz(n), 0)
    else
        mem_array_make_list_vt<natLt(n)>(n, list_vt_nil())

fn count_of{n:nat}(layout: !FontSpanLayoutOf(n)):<> int(n) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
in
    n
end

fn total_put{n:nat}(layout: !FontSpanLayoutOf(n), x: FontSpanWidth):<!wrt> void = let
    val+ @FontSpanLayout(analysis, spans, owners, rows, indices, count, total, dir) = layout
    val () = total := x
    prval () = fold@(layout)
in
    ()
end

fn walked{n,s,d,t:nat | s <= SZ_MAX; n <= d}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrderOf(t),
    map: !arrayptr(natLt(n), s),
    seen: !BufN(d),
    scalars: int(s)
):<1> FontSpanOrderStateOf(n) = let
    val mapped = font_span_order_map(layout, map, scalars)
in
    if mapped then
        font_span_order_walk(layout, visual, map, seen, scalars)
    else
        font_span_order_broken{n}(@{count = 0, x = 0, ok = true})
end

(* The total advance is the walk's running advance, a width by its type. *)
fn total_fits{n:nat}(layout: !FontSpanLayoutOf(n), final: FontSpanOrderStateOf(n)):<!wrt> bool =
    if final.ok then let
        val () = total_put(layout, final.x)
    in
        true
    end else
        false

(* The map names the part of every scalar, the first part where none was written. *)
fn ordered{n:pos}{s,t:nat | s <= SZ_MAX}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrderOf(t),
    scalars: int(s)
):<1> bool = let
    val map = mem_array_make_elt<natLt(n)>(i2sz(scalars), 0)
    val seen = flag_table(count_of(layout))
    val initial = walked(layout, visual, map, seen, scalars)
    val final = font_span_order_tail(layout, seen, initial)
    val () = mem_array_free<natLt(n)>(map, i2sz(scalars))
    and () = bufn_free(seen)
in
    total_fits(layout, final)
end

(* A layout of no parts orders a line of no visual positions: its order table and its width are as they were made. *)
fn ordered_parts{n,s,t:nat | s <= SZ_MAX}(
    layout: !FontSpanLayoutOf(n),
    visual: !BidiOrderOf(t),
    scalars: int(s)
):<1> bool =
    if count_of(layout) > 0 then
        ordered(layout, visual, scalars)
    else
        bidi_order_count(visual) = 0

implement font_span_order(assets, layout) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
    val+ NativeTextAnalysis(text, doc, scripts, breaks, graphemes, source_length) = a
    val+ NativeTextAssets(aux, words, lines, east) = assets
    val+ NativeTextAux(base, s, b, br, mirrors) = aux
in
    case+ bidi_document_line(doc, b, text, 0, scalar_count(text)) of
    | ~LineRejected() => Some_vt(SpanItems())
    | ~LineOrdered(visual) => let
            val result = ordered_parts(layout, visual, scalar_count(text))
            val () = bidi_order_dispose(visual)
        in
            if result then None_vt() else Some_vt(SpanItems())
        end
end
