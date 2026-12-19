#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"

fn skip(kind: FontSpanPartKind):<> bool =
    case+ kind of
    | SpanTextPart() => false
    | SpanTabPart() => false
    | SpanLineEndPart() => false
    | SpanSkipPart() => true

fun check{m,n,i:nat | i + m <= n; n <= SZ_MAX} .<m>. (
    left: int(m),
    f: !Font,
    runs: !FontSpanRunsOf(n),
    layout: !FontSpanLayoutOf(n),
    index: int(i)
):<1> FontRunStatus =
    if left = 0 then
        FontRunReady()
    else let
        val row = font_span_part_at(layout, index)
    in
        case+ skip(row.kind) of
        | true => check(left - 1, f, runs, layout, index + 1)
        | false =>
            case+ font_span_runs_check(runs, index, f) of
            | FontRunReady() => check(left - 1, f, runs, layout, index + 1)
            | FontRunFace() => FontRunFace()
            | FontRunScale() => FontRunScale()
            | FontRunOverflow() => FontRunOverflow()
            | FontRunRaster() => FontRunRaster()
            | FontRunGraph() => FontRunGraph()
    end

implement font_span_check(f, layout) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
in
    check(n, f, runs, layout, 0)
end
