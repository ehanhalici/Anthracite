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
    lookup = int,
    node = int,
    action = natLte(65535),
    next = int,
    generation = int,
    matched = bool,
    context = OtContextMatch(1),
    chain = GlyphContextChain
}

datavtype GlyphSubstitutionStack =
    {n:nat}{l:addr} GlyphSubstitutionStack of (arrayptr(GlyphSubstitutionFrame, l, n), int(n), int)
