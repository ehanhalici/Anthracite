#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

fun paint_slot{b:bool}(
    slot: !option_vt(FontNativeRun, b),
    f: !Font,
    r: !Rend,
    paint: TextPaint,
    x: double,
    y: double,
    c: uint
): FontRunStatus =
    case+ slot of
    | None_vt() => FontRunGraph()
    | Some_vt(run) => let
            val+ FontNativeRun(p, token) = run
        in
            if paint.selection then let
                val () = font_position_select(r, p, paint.range, x, y, paint.height, c)
            in
                FontRunReady()
            end else
                font_position_paint(f, r, p, token, paint.range, x, y, c)
        end

fun slot{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    f: !Font,
    r: !Rend,
    paint: TextPaint,
    x: double,
    y: double,
    c: uint
): FontRunStatus = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(i))
    val result = paint_slot(!cell, f, r, paint, x, y, c)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fun tab(r: !Rend, part: FontSpanPart, paint: TextPaint, x: double, y: double, c: uint): void =
    if paint.selection
        andalso igt(part.sourceEnd, paint.range.start)
        andalso ilt(part.sourceStart, paint.range.finish)
    then
        rend_quad_pixels(
            r,
            u_zero(),
            ShadeSolid(),
            x + n_i2d(part.x) / 64.0,
            y,
            n_i2d(part.width) / 64.0,
            n_i2d(paint.height),
            0.0,
            0.0,
            0.0,
            0.0,
            c
        )
    else
        ()

fun part{n,i:nat | i < n}(
    f: !Font,
    r: !Rend,
    runs: !FontSpanRunsOf(n),
    i: int(i),
    p: FontSpanPart,
    paint: TextPaint,
    x: double,
    y: double,
    c: uint
): FontRunStatus =
    case+ p.kind of
    | SpanLineEndPart() => FontRunReady()
    | SpanSkipPart() => FontRunReady()
    | SpanTabPart() => let
            val () = tab(r, p, paint, x, y, c)
        in
            FontRunReady()
        end
    | SpanTextPart() => slot(runs, i, f, r, paint, x + n_i2d(p.x) / 64.0, y, c)

(* The part named by an order word is parsed once against the part count; out of range is a graph failure. *)
fun ordered_part{n:nat}(
    f: !Font,
    r: !Rend,
    layout: !FontSpanLayoutOf(n),
    word: I32,
    paint: TextPaint,
    x: double,
    y: double,
    c: uint
): FontRunStatus = let
    val+ FontSpanLayout(a, items, runs, rows, unused, count, w, d) = layout
in
    if word >= 0 then (
        if word < count then
            part(f, r, runs, word, font_span_part_at(layout, word), paint, x, y, c)
        else
            FontRunGraph()
    ) else
        FontRunGraph()
end

fun walk{m,n,i,k:nat | 4 * (i + m) <= k; k <= SZ_MAX} .<m>. (
    left: int(m),
    f: !Font,
    r: !Rend,
    layout: !FontSpanLayoutOf(n),
    order: !BufN(k),
    paint: TextPaint,
    x: double,
    y: double,
    c: uint,
    i: int(i)
): FontRunStatus =
    if left = 0 then
        FontRunReady()
    else let
        val status = ordered_part(f, r, layout, bufn_get32(order, i), paint, x, y, c)
    in
        case+ status of
        | FontRunReady() => walk(left - 1, f, r, layout, order, paint, x, y, c, i + 1)
        | FontRunFace() => status
        | FontRunScale() => status
        | FontRunOverflow() => status
        | FontRunRaster() => status
        | FontRunGraph() => status
    end

implement font_span_paint(f, r, layout, paint, x, y, c) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, w, d) = layout
    val status = font_span_check(f, layout)
in
    case+ status of
    | FontRunReady() => walk(n, f, r, layout, order, paint, x, y, c, 0)
    | FontRunFace() => status
    | FontRunScale() => status
    | FontRunOverflow() => status
    | FontRunRaster() => status
    | FontRunGraph() => status
end
