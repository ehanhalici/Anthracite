#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"

fun check{n:nat} .<n>. (
    left: int(n),
    stack: !GlyphSubstitutionStack,
    lookup: int,
    node: int,
    generation: int,
    remaining: &int >> int
): GlyphPassStatus =
    if left = 0 then
        GlyphPassApplied()
    else if ile(remaining, 0) then
        GlyphPassCapacity()
    else let
        val () = remaining := isub(remaining, 1)
    in
        case+ glyph_substitution_stack_get(stack, left - 1) of
        | @{found = false, frame = _} => GlyphPassReference()
        | @{found = true, frame = frame} =>
            if ieq(frame.lookup, lookup)
                andalso ieq(frame.node, node)
                andalso ieq(frame.generation, generation)
            then
                GlyphPassReference()
            else
                check(left - 1, stack, lookup, node, generation, remaining)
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
