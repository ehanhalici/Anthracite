#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_engine.sats"

fun illegal{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(0)
): GlyphPassResult(1) =
    glyph_substitution_lookup(
        b,
        g,
        m,
        run,
        0,
        @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1}
    )
