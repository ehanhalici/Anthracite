#include "data_font/glyph/substitution/glyph_substitution_stage_internal.hats"

implement glyph_substitution_stage_dispose(stage) = let
    val+ ~GlyphSubstitutionStage(g, ids, options, count) = stage
in
    ot_substitution_graph_dispose(g);
    bufn_free(ids)
end
