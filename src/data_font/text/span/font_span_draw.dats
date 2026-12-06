#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "os/cstr.sats"

fun part_draw{n,r:nat | r < n}(
    f: !Font,
    r: !Rend,
    runs: !FontSpanRunsOf(n),
    row: int(r),
    part: FontSpanPart,
    x: double,
    y: double,
    color: uint
): FontRunStatus =
    case+ part.kind of
    | SpanTabPart() => FontRunReady()
    | SpanLineEndPart() => FontRunReady()
    | SpanSkipPart() => FontRunReady()
    | SpanTextPart() => let
            val result = font_span_runs_draw(runs, row, f, r, x + n_i2d(part.x) / 64.0, y, color)
        in
            result.status
        end

(* The part named by an order word is parsed once against the part count; out of range is a graph failure. *)
fun ordered_draw{n:nat}(
    f: !Font,
    r: !Rend,
    layout: !FontSpanLayoutOf(n),
    word: I32,
    x: double,
    y: double,
    color: uint
): FontRunStatus = let
    val+ FontSpanLayout(a, items, runs, rows, unused, count, width, direction) = layout
in
    if word >= 0 then (
        if word < count then
            part_draw(f, r, runs, word, font_span_part_at(layout, word), x, y, color)
        else
            FontRunGraph()
    ) else
        FontRunGraph()
end

fun walk{m,n,i,c:nat | 4 * (i + m) <= c; c <= SZ_MAX} .<m>. (
    left: int(m),
    f: !Font,
    r: !Rend,
    layout: !FontSpanLayoutOf(n),
    order: !BufN(c),
    x: double,
    y: double,
    color: uint,
    index: int(i)
): FontRunStatus =
    if left = 0 then
        FontRunReady()
    else
        case+ ordered_draw(f, r, layout, bufn_get32(order, index), x, y, color) of
        | FontRunReady() => walk(left - 1, f, r, layout, order, x, y, color, index + 1)
        | FontRunFace() => FontRunFace()
        | FontRunScale() => FontRunScale()
        | FontRunOverflow() => FontRunOverflow()
        | FontRunRaster() => FontRunRaster()
        | FontRunGraph() => FontRunGraph()

implement font_span_draw(f, r, layout, x, y, color) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    case+ font_span_check(f, layout) of
    | FontRunReady() => walk(n, f, r, layout, order, x, y, color, 0)
    | FontRunFace() => FontRunFace()
    | FontRunScale() => FontRunScale()
    | FontRunOverflow() => FontRunOverflow()
    | FontRunRaster() => FontRunRaster()
    | FontRunGraph() => FontRunGraph()
end
