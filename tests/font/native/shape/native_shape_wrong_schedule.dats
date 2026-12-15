#include "data_font/glyph/position/glyph_position_schedule_internal.hats"

fun illegal{nb:nat}{gp:nat | gp <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0)
): GlyphPositionStageResult = glyph_position_schedule_apply_bound(b, g, s, m, p, PositionRTL())
