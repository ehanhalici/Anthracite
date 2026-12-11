#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/private/font_run_work.sats"
staload "core_render/render.sats"
#include "data_font/raster/font_run_fold.hats"

typedef Paint = @{
    face = FontGlyphFace,
    scale = GlyphScale,
    range = TextRange,
    weight = TextWeight,
    x = double,
    y = double,
    c = uint
}

implement font_run_fold$step<FontRunStatus,Font,Rend,Paint> (f, r, e, d, v, origin, done) =
    if v.core.ignorable
        orelse ilt(v.core.sourceStart, e.range.start)
        orelse ige(v.core.sourceStart, e.range.finish)
    then
        FontRunReady()
    else
        font_run_raster(
            f,
            r,
            e.face,
            e.weight,
            v.core.glyph,
            e.scale,
            origin,
            v.position,
            e.x,
            e.y,
            e.c
        )

implement font_run_fold$live<FontRunStatus> (status) = font_run_ready(status)

implement font_position_paint(f, r, p, token, range, weight, x, y, c) = let
    var e: Paint = @{
        face = token.face,
        scale = glyph_position_scale(p),
        range = range,
        weight = weight,
        x = x,
        y = y,
        c = c
    }
in
    font_run_fold<FontRunStatus,Font,Rend,Paint>(p, f, r, e, font_run_measure(p), FontRunReady())
end
