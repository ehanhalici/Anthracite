#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_engine_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stage_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_schedule.sats"

fun illegal{nb,im:nat | im <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    s: !OtShapeSchedule(1, n),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(0),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot
): GlyphSubstitutionStageResult = glyph_substitution_schedule_slot_bound(b, g, s, m, run, slot)
