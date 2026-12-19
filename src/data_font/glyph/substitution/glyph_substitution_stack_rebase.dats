#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"

fn chained(
    stack: !GlyphSubstitutionStack,
    index: int,
    frame: GlyphSubstitutionFrame,
    arena: &GlyphContextArena >> GlyphContextArena,
    run: !GlyphRun(1),
    insertion: GlyphContextInsertion,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus = let
    val+ GlyphRun(phase, meta, s) = run
    val result = glyph_context_arena_rebase(arena, frame.chain, s, meta, insertion, remaining)
in
    if glyph_substitution_stack_set(
        stack,
        index,
        glyph_substitution_frame_chain(frame, result.chain)
    )
    then
        result.status
    else
        GlyphPassReference()
end

fn rebase(
    stack: !GlyphSubstitutionStack,
    index: int,
    arena: &GlyphContextArena >> GlyphContextArena,
    run: !GlyphRun(1),
    insertion: GlyphContextInsertion,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus = let
    val frame = glyph_substitution_stack_get(stack, index)
in
    if glyph_substitution_frame_present(frame.state) then
        chained(stack, index, frame, arena, run, insertion, remaining)
    else
        GlyphPassReference()
end

fun frames{n:nat} .<n>. (
    left: int(n),
    stack: !GlyphSubstitutionStack,
    arena: &GlyphContextArena >> GlyphContextArena,
    run: !GlyphRun(1),
    insertion: GlyphContextInsertion,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus =
    if left = 0 then
        GlyphPassApplied()
    else let
        val status = rebase(stack, left - 1, arena, run, insertion, remaining)
    in
        case+ status of
        | GlyphPassApplied() => frames(left - 1, stack, arena, run, insertion, remaining)
        | GlyphPassDomain() => status
        | GlyphPassReference() => status
        | GlyphPassCapacity() => status
    end

implement glyph_substitution_stack_rebase(stack, depth, arena, run, insertion, remaining) = let
    val d = airlock_int(depth)
in
    if d < 0 then let
        val () = println!("event=glyph_substitution_rebase status=rejected reason=negative_depth")
    in
        GlyphPassReference()
    end else
        frames(d, stack, arena, run, insertion, remaining)
end
