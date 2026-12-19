#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"

fun check{n:nat} .<n>. (
    left: int(n),
    stack: !GlyphSubstitutionStack,
    lookup: int,
    node: int,
    generation: int,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus =
    if left = 0 then
        GlyphPassApplied()
    else let
        val steps = remaining
    in
        if steps <= 0 then
            GlyphPassCapacity()
        else let
            val () = remaining := steps - 1
            val frame = glyph_substitution_stack_get(stack, left - 1)
        in
            if not(glyph_substitution_frame_present(frame.state)) then
                GlyphPassReference()
            else if ieq(frame.lookup, lookup)
                andalso ieq(frame.node, node)
                andalso ieq(frame.generation, generation)
            then
                GlyphPassReference()
            else
                check(left - 1, stack, lookup, node, generation, remaining)
        end
    end

implement glyph_substitution_stack_cycle(stack, depth, lookup, node, generation, remaining) = let
    val d = airlock_int(depth)
in
    if d < 0 then let
        val () = println!("event=glyph_substitution_cycle status=rejected reason=negative_depth")
    in
        GlyphPassReference()
    end else
        check(d, stack, lookup, node, generation, remaining)
end
