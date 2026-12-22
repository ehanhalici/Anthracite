staload "foundation/arith.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"

(* SubstitutionMissing is the frame answered for a depth outside the stack: it is never stored. *)
datatype GlyphSubstitutionFrameState =
      SubstitutionEnter
    | SubstitutionActions
    | SubstitutionMissing

(* action is the cursor into the matched rule's action records: at most their uint16 count, so the cursor
   after the last record still fits. *)
typedef GlyphSubstitutionFrame = @{
    state = GlyphSubstitutionFrameState,
    lookup = natLte(65535),
    node = GlyphLinkId,
    action = natLte(65535),
    next = GlyphLinkId,
    generation = Sz,
    matched = bool,
    context = OtContextMatch(1),
    chain = GlyphContextChain
}

(* The bytes of one frame (the layout of GlyphSubstitutionFrame above, which
   substitution_engine_stress tests against sizeof): the capacity divides a byte budget by two of
   them, a quotient by a positive constant the solver can use. A layout change breaks that test and
   this value is updated by hand. *)
macdef GLYPH_SUBSTITUTION_FRAME_BYTES = 80

datavtype GlyphSubstitutionStack =
    {n:nat | n <= SZ_MAX}{x:nat | x <= SZ_MAX}{l:addr} GlyphSubstitutionStack of (
        arrayptr(GlyphSubstitutionFrame, l, n),
        int(n),
        int(x)
    )
