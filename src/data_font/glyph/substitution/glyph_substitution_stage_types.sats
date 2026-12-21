staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

datavtype GlyphSubstitutionStageResult =
    SubStageResult of (GlyphRun(1), GlyphPassStatus, Nat, Nat)
