staload "data_font/glyph/run/glyph_run_types.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stack_types.sats"

(* The bytes of the three columns of one glyph row (GlyphCore, GlyphLinks and GlyphPosition, which
   substitution_engine_stress tests against sizeof): the capacity divides a byte budget by two rows
   of them, a quotient by a positive constant the solver can use. A layout change breaks that test
   and this value is updated by hand. *)
macdef GLYPH_SUBSTITUTION_COLUMN_BYTES = 120

(* The ligature scratch tables, so the match walks over them are proven: glyphs is a typed column of glyph ids, nodes a word table
   (a node id is bounded by the run it is of, which changes between runs), weights a typed column of component counts. The slot count q (the longest input sequence) is kept beside
   them: every table holds q entries. *)
datavtype GlyphSubstitutionWorkspace =
    {c:nat}{q:pos | q <= 65535; 4 * q <= c} GlyphSubstitutionWorkspace of (
        GlyphContextWindow,
        GlyphSubstitutionStack,
        GlyphContextArena,
        Buf,
        arrayptr(natLte(65535), q),
        BufN(c),
        arrayptr(GlyphComponents, q),
        int(q),
        Nat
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
    depth = Sz,
    status = GlyphPassStatus,
    next = GlyphLinkId,
    matched = bool
}

datatype GlyphSubstitutionTraversal =
      SubForward
    | SubReverse

typedef GlyphSubstitutionCounts = @{
    status = GlyphPassStatus,
    visited = Nat,
    matches = Sz
}

(* input is the longest input sequence of the graph, 1 .. 65535, the size of the ligature scratch tables; it is 1
   when the limits are not valid (status is then a reference fault and nothing is allocated). *)
typedef GlyphSubstitutionCapacity = [k:pos | k <= 65535][r,f,t:nat | f <= SZ_MAX] @{
    status = GlyphPassStatus,
    rows = int(r),
    frames = int(f),
    slots = int(t),
    input = int(k)
}
