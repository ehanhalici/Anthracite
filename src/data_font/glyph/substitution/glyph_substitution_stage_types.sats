staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"

(* One lookup id word per planned lookup: 4*n <= c, so the stage walk reads proven words. *)
datavtype GlyphSubstitutionStage =
    {c,n:nat | 4 * n <= c} GlyphSubstitutionStage of (
        OtSubstitutionGraph,
        BufN(c),
        GlyphSubstitutionOptions,
        int(n)
    )

datavtype GlyphSubstitutionStageRead =
      SubStageAccepted of GlyphSubstitutionStage
    | SubStageRejected of OtError

datavtype GlyphSubstitutionStageResult =
    SubStageResult of (GlyphRun(1), GlyphPassStatus, int, int)
