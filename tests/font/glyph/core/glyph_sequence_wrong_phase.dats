#include "share/atspre_staload.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_work.sats"

fun illegal{nb,im:nat | im <= nb}(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntryOf(im),
    run: &GlyphRun(2) >> GlyphRun(2),
    output: &Buf >> Buf,
    remaining: &WorkLeft >> WorkLeft
): GlyphSubstitutionStep = glyph_substitution_multiple(b, entry, run, 0, output, 8, remaining)
