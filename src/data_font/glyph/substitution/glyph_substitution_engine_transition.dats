#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

fun dispatch{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    o: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    frame: GlyphSubstitutionFrame,
    depth: int,
    generation: &int >> int,
    remaining: &int >> int
): GlyphSubstitutionEvent =
    case+ frame.state of
    | SubstitutionEnter() =>
        glyph_substitution_enter(b, g, m, run, o, w, depth, generation, remaining)
    | SubstitutionActions() => glyph_substitution_actions(b, run, w, depth, generation, remaining)

fun loaded(
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    depth: int
): GlyphSubstitutionFrameRead = let
    val+ @GlyphSubstitutionWorkspace(
        window,
        stack,
        arena,
        output,
        glyphs,
        nodes,
        weights,
        maximum
    ) = w
    val read = glyph_substitution_stack_get(stack, depth)
    prval () = fold@(w)
in
    read
end

implement glyph_substitution_transition(b, g, m, run, o, w, depth, generation, remaining) =
    case+ loaded(w, depth) of
    | @{found = false, frame = _} => glyph_substitution_event_fault(GlyphPassReference())
    | @{found = true, frame = frame} =>
        dispatch(b, g, m, run, o, w, frame, depth, generation, remaining)
