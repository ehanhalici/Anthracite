#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/private/font_run_work.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
#include "data_font/raster/font_run_fold.hats"

fn box(
    r: !Rend,
    v: GlyphView,
    range: TextRange,
    origin: FontRunPen,
    x: double,
    y: double,
    h: PaintHeight,
    c: uint
):<1> void =
    if v.core.sourceEnd > range.start
        andalso v.core.sourceStart < range.finish
        andalso v.position.xAdvance > 0
    then
        rend_quad_pixels(
            r,
            tex_none(),
            ShadeSolid(),
            x + n_i2d(origin.x) / 64.0,
            y,
            n_i2d(v.position.xAdvance) / 64.0,
            n_i2d(h),
            0.0,
            0.0,
            0.0,
            0.0,
            c
        )
    else
        ()

typedef Select = @{
    range = TextRange,
    x = double,
    y = double,
    h = PaintHeight,
    c = uint
}

implement font_run_fold$step<FontRunNone,FontRunNone,Rend,Select> (
    f,
    r,
    e,
    d,
    v,
    origin,
    done
) = let
    val () = box(r, v, e.range, origin, e.x, e.y, e.h, e.c)
in
    FontRunNone()
end

implement font_position_select(r, p, range, x, y, h, c) = let
    var e: Select = @{range = range, x = x, y = y, h = h, c = c}
    var none = FontRunNone()
    val done = font_run_fold<FontRunNone,FontRunNone,Rend,Select>(
        p,
        none,
        r,
        e,
        font_run_measure(p),
        FontRunNone()
    )
in
    case+ done of
    | FontRunNone() => ()
end
