staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/text/run/font_run.sats"
staload "core_render/render.sats"

typedef FontRunPen = @{
    x = int,
    y = int
}

typedef FontRunQuad = @{
    x = double,
    y = double,
    w = double,
    h = double
}

fun font_run_binding_check(f: !Font, p: !GlyphPositioned(1), binding: FontRunBinding): FontRunStatus
fun font_run_initial(direction: GlyphPositionDirection, extent: FontRunExtent): FontRunPen
fun font_run_origin(
    direction: GlyphPositionDirection,
    pen: FontRunPen,
    position: GlyphPosition
): FontRunPen
fun font_run_next(
    direction: GlyphPositionDirection,
    pen: FontRunPen,
    position: GlyphPosition
): FontRunPen
fun font_run_quad(
    origin: FontRunPen,
    position: GlyphPosition,
    scale: GlyphScale,
    g: gmet,
    x: double,
    baseline: double
): FontRunQuad
fun font_run_raster(
    f: !Font,
    r: !Rend,
    face: FontGlyphFace,
    weight: TextWeight,
    glyph: int,
    scale: GlyphScale,
    origin: FontRunPen,
    position: GlyphPosition,
    x: double,
    baseline: double,
    color: uint
): FontRunStatus
