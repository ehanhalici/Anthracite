staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"

datatype GlyphSubstitutionStepKind =
      SubstitutionDone
    | SubstitutionNested

typedef GlyphSubstitutionStep = @{
    kind = GlyphSubstitutionStepKind,
    status = GlyphPassStatus,
    next = GlyphLinkId,
    matched = bool,
    context = OtContextMatch(1),
    chain = GlyphContextChain,
    insertion = GlyphContextInsertion
}

(* alternate is the 1-based choice of an alternate lookup (a feature value): 0 chooses none. *)
typedef GlyphSubstitutionOptions = @{
    selection = GlyphSelection,
    alternate = Nat
}
