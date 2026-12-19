#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

(* Every step spends at least one unit of remaining, so the budget is the measure:
   left starts at it and reaching zero is the same capacity fault. *)
fun walk{nb,im,en:nat | im <= nb}{n:nat}{gm:nat | gm <= nb} .<n>. (
    left: int(n),
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    o: GlyphSubstitutionOptions,
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    depth: Sz,
    generation: &Sz >> Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent =
    if left = 0 then
        glyph_substitution_event_fault(GlyphPassCapacity())
    else let
        val steps = remaining
    in
        if steps <= 0 then
            glyph_substitution_event_fault(GlyphPassCapacity())
        else let
            val () = remaining := steps - 1
            val event = glyph_substitution_transition(
                b,
                entries,
                m,
                run,
                o,
                w,
                depth,
                generation,
                remaining
            )
        in
            case+ event.kind of
            | SubReturned() => event
            | SubFault() => event
            | SubContinue() =>
                walk(left - 1, b, entries, m, run, o, w, event.depth, generation, remaining)
        end
    end

fn prepare(
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    lookup: int,
    node: int,
    generation: int
):<!wrt> bool = let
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
    val () = glyph_context_arena_reset(arena)
    val ok = glyph_substitution_stack_set(
        stack,
        0,
        glyph_substitution_frame_enter(lookup, node, generation)
    )
    prval () = fold@(w)
in
    ok
end

implement glyph_substitution_nested(b, entries, m, run, lookup, node, o, w, generation, remaining) =
    if prepare(w, lookup, node, generation) then let
        val left = airlock_int(remaining)
    in
        (* an exhausted (or negative) budget is the capacity fault, spelled out instead of clamped to zero *)
        if left <= 0 then
            glyph_substitution_event_fault(GlyphPassCapacity())
        else
            walk(left, b, entries, m, run, o, w, 0, generation, remaining)
    end else
        glyph_substitution_event_fault(GlyphPassReference())
