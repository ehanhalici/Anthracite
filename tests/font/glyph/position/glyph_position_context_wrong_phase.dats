#include "data_font/glyph/position/glyph_position_schedule_internal.hats"

fun illegal{nb:nat}{gp:nat | gp <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(1),
    w: !GlyphContextWindow,
    capacity: GlyphPositionLookupGraphCapacity
): GlyphPositionStageResult =
    glyph_position_schedule_execute(b, g, s, m, p, PositionLTR(), w, capacity)
