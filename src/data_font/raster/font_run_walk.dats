#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/private/font_run_work.sats"
#include "data_font/raster/font_run_fold.hats"

fun raster(
    f: !Font,
    r: !Rend,
    face: FontGlyphFace,
    view: GlyphView,
    scale: GlyphScale,
    origin: FontRunPen,
    x: double,
    y: double,
    color: uint
): FontRunRasterResult =
    if view.core.ignorable then
        @{status = FontRunReady(), drawn = 0}
    else
        font_run_raster(f, r, face, view.core.glyph, scale, origin, view.position, x, y, color)

typedef Draw = @{
    face = FontGlyphFace,
    scale = GlyphScale,
    x = double,
    y = double,
    color = uint
}

implement font_run_fold$step<FontRunExtent,Font,Rend,Draw> (f, r, e, d, v, origin, extent) = let
    val drawn = raster(f, r, e.face, v, e.scale, origin, e.x, e.y, e.color)
in
    font_run_extent_add(extent, drawn.status, drawn.drawn)
end

implement font_run_fold$live<FontRunExtent> (extent) = font_run_ready(extent.status)

implement font_run_walk(f, r, p, binding, x, y, c, extent) = let
    var e: Draw = @{face = binding.face, scale = glyph_position_scale(p), x = x, y = y, color = c}
in
    font_run_fold<FontRunExtent,Font,Rend,Draw>(p, f, r, e, extent, extent)
end
