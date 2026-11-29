staload "mem.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stack_types.sats"

(* glyphs and nodes share one capacity c; nodes and weights are the ligature scratch tables, BufN so the match walks over them are proven. *)
datavtype GlyphSubstitutionWorkspace =
    {c,d:nat} GlyphSubstitutionWorkspace of (
        GlyphContextWindow,
        GlyphSubstitutionStack,
        GlyphContextArena,
        Buf,
        BufN(c),
        BufN(c),
        BufN(d),
        int
    )

datavtype GlyphSubstitutionWorkspaceRead =
      SubWorkspaceAccepted of GlyphSubstitutionWorkspace
    | SubWorkspaceRejected of GlyphPassStatus

(* A face keeps one workspace across shaping calls: empty until the first call that needs it. *)
datavtype GlyphSubstitutionSlot =
      SubSlotEmpty
    | SubSlotReady of GlyphSubstitutionWorkspace

datatype GlyphSubstitutionEventKind =
      SubContinue
    | SubReturned
    | SubFault

typedef GlyphSubstitutionEvent = @{
    kind = GlyphSubstitutionEventKind,
    depth = int,
    status = GlyphPassStatus,
    next = int,
    matched = bool
}

datatype GlyphSubstitutionTraversal =
      SubForward
    | SubReverse

typedef GlyphSubstitutionCounts = @{
    status = GlyphPassStatus,
    visited = int,
    matches = int
}

typedef GlyphSubstitutionCapacity = @{
    status = GlyphPassStatus,
    rows = int,
    frames = int,
    slots = int
}
