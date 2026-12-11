staload "mem.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

fun font_hit_edge(query: TextQuery, source: int, x: int, best: TextHit): TextHit
fun font_position_hit(p: !GlyphPositioned(1), offset: int, query: TextQuery, best: TextHit): TextHit
fun font_position_paint(
    f: !Font,
    r: !Rend,
    p: !GlyphPositioned(1),
    token: FontNativeToken,
    range: TextRange,
    weight: TextWeight,
    x: double,
    y: double,
    color: uint
): FontRunStatus
fun font_position_select(
    r: !Rend,
    p: !GlyphPositioned(1),
    range: TextRange,
    x: double,
    y: double,
    height: int,
    color: uint
): void
