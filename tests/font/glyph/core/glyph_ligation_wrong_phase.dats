#include "share/atspre_staload.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_work.sats"

fun illegal
    {nb,im:nat | im <= nb}
    {c,d:nat}
    {q:pos | q <= 65535; 4 * q <= c; q <= d}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    entry: !OtSubstitutionGraphEntryOf(im),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(2) >> GlyphRun(2),
    options: GlyphSubstitutionOptions,
    glyphs: !arrayptr(natLte(65535), d),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    slots: int(q),
    remaining: &WorkLeft >> WorkLeft
): GlyphSubstitutionStep =
    glyph_substitution_ligature(
        b,
        entry,
        m,
        run,
        options,
        0,
        glyphs,
        nodes,
        weights,
        slots,
        remaining
    )
