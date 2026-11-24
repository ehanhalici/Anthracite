#include "data_font/glyph/position/glyph_position_schedule_internal.hats"
fun illegal{nb:nat}{sq:nat}(b: !BufN(nb),g: !OtPositionGraph,s: !OtShapeSchedule(1,sq),m: !GlyphMetadata,p: GlyphPositioned(0)): GlyphPositionStageResult =
  glyph_position_schedule_apply(b,g,s,m,p,PositionRTL())
