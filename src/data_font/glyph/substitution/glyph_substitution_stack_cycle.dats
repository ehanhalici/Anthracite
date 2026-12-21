#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"

fun check{n:nat} .<n>. (
    left: int(n),
    stack: !GlyphSubstitutionStack,
    lookup: natLte(65535),
    node: GlyphLinkId,
    generation: Sz,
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

implement glyph_substitution_stack_cycle(stack, depth, lookup, node, generation, remaining) =
    check(depth, stack, lookup, node, generation, remaining)
