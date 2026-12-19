#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

fn dispatch{nb,im,en:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    o: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    frame: GlyphSubstitutionFrame,
    depth: Sz,
    generation: &Sz >> Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent =
    case+ frame.state of
    | SubstitutionEnter() =>
        glyph_substitution_enter(b, entries, m, run, o, w, depth, generation, remaining)
    | SubstitutionActions() => glyph_substitution_actions(b, run, w, depth, generation, remaining)
    | SubstitutionMissing() => glyph_substitution_event_fault(GlyphPassReference())

implement glyph_substitution_frame_at(w, depth) = let
    val+ @GlyphSubstitutionWorkspace(
        window,
        stack,
        arena,
        output,
        glyphs,
        nodes,
        weights,
        slots,
        maximum
    ) = w
    val read = glyph_substitution_stack_get(stack, depth)
    prval () = fold@(w)
in
    read
end

implement glyph_substitution_transition(
    b,
    entries,
    m,
    run,
    o,
    w,
    depth,
    generation,
    remaining
) = let
    val frame = glyph_substitution_frame_at(w, depth)
in
    dispatch(b, entries, m, run, o, w, frame, depth, generation, remaining)
end
