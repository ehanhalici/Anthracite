#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_hit.sats"
staload "data_font/raster/font_position.sats"
#include "foundation/checked_ix.hats"

fun queried{b:bool}(
    slot: !option_vt(FontNativeRun, b),
    offset: int,
    query: TextQuery,
    best: TextHit
): TextHit =
    case+ slot of
    | None_vt() => best
    | Some_vt(run) => let
            val+ FontNativeRun(p, token) = run
        in
            font_position_hit(p, offset, query, best)
        end

fun text{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    offset: int,
    query: TextQuery,
    best: TextHit
): TextHit = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(i))
    val result = queried(!cell, offset, query, best)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fun part{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    p: FontSpanPart,
    query: TextQuery,
    best: TextHit
): TextHit =
    case+ p.kind of
    | SpanTextPart() => text(runs, i, p.x, query, best)
    | SpanTabPart() => font_hit_edge(
            query,
            p.sourceEnd,
            iadd(p.x, p.width),
            font_hit_edge(query, p.sourceStart, p.x, best)
        )
    | SpanLineEndPart() => best
    | SpanSkipPart() => best

(* The part named by an order word is parsed once against the part count; out of range contributes no hit. *)
fun ordered_hit{n:nat}(
    layout: !FontSpanLayoutOf(n),
    word: I32,
    query: TextQuery,
    best: TextHit
): TextHit = let
    val+ FontSpanLayout(a, items, runs, parts, unused, count, width, direction) = layout
in
    if word >= 0 then (
        if word < count then
            part(runs, word, font_span_part_at(layout, word), query, best)
        else
            best
    ) else
        best
end

fun walk{m,n,i,c:nat | 4 * (i + m) <= c; c <= SZ_MAX} .<m>. (
    left: int(m),
    layout: !FontSpanLayoutOf(n),
    order: !BufN(c),
    query: TextQuery,
    i: int(i),
    best: TextHit
): TextHit =
    if left = 0 then
        best
    else
        walk(
            left - 1,
            layout,
            order,
            query,
            i + 1,
            ordered_hit(layout, bufn_get32(order, i), query, best)
        )

implement font_span_hit(layout, query) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
    val result = walk(n, layout, order, query, 0, @{distance = SIGNED_INT_MAX_VALUE, value = 0})
in
    checked_nat("font_span_hit", result.value)
end
