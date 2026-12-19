#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
#include "data_font/text/span/font_span_fold.hats"

fn paint_slot{b:bool}(
    slot: !option_vt(FontNativeRun, b),
    f: !Font,
    r: !Rend,
    paint: TextPaint,
    x: double,
    y: double,
    c: uint
):<1> FontRunStatus =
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
                font_position_paint(f, r, p, token, paint.range, paint.style, x, y, c)
        end

fn slot{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    f: !Font,
    r: !Rend,
    paint: TextPaint,
    x: double,
    y: double,
    c: uint
):<1> FontRunStatus = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(i))
    val result = paint_slot(!cell, f, r, paint, x, y, c)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fn tab(r: !Rend, part: FontSpanPart, paint: TextPaint, x: double, y: double, c: uint):<1> void =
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

fn part{n,i:nat | i < n}(
    f: !Font,
    r: !Rend,
    runs: !FontSpanRunsOf(n),
    i: int(i),
    p: FontSpanPart,
    paint: TextPaint,
    x: double,
    y: double,
    c: uint
):<1> FontRunStatus =
    case+ p.kind of
    | SpanLineEndPart() => FontRunReady()
    | SpanSkipPart() => FontRunReady()
    | SpanTabPart() => let
            val () = tab(r, p, paint, x, y, c)
        in
            FontRunReady()
        end
    | SpanTextPart() => slot(runs, i, f, r, paint, x + n_i2d(p.x) / 64.0, y, c)

typedef Painter = @{
    paint = TextPaint,
    x = double,
    y = double,
    c = uint
}

implement font_span_fold$step<FontRunStatus,Font,Rend,Painter> (f, r, e, runs, row, p, status) =
    part(f, r, runs, row, p, e.paint, e.x, e.y, e.c)

implement font_span_fold$bad<FontRunStatus> (status) = FontRunGraph()

implement font_span_fold$live<FontRunStatus> (status) =
    case+ status of
    | FontRunReady() => FontSpanGo()
    | FontRunFace() => FontSpanStop()
    | FontRunScale() => FontSpanStop()
    | FontRunOverflow() => FontSpanStop()
    | FontRunRaster() => FontSpanStop()
    | FontRunGraph() => FontSpanStop()

implement font_span_paint(f, r, layout, paint, x, y, c) = let
    val status = font_span_check(f, layout)
    var e: Painter = @{paint = paint, x = x, y = y, c = c}
in
    case+ status of
    | FontRunReady() => font_span_fold<FontRunStatus,Font,Rend,Painter>(f, r, e, layout, status)
    | FontRunFace() => status
    | FontRunScale() => status
    | FontRunOverflow() => status
    | FontRunRaster() => status
    | FontRunGraph() => status
end
