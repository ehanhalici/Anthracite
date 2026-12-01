#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"
staload "mem.sats"
#include "mem_array.hats"

(* A nesting maximum outside 1..limit leaves a one-frame stack that admits no nesting: glyph_substitution_stack_reserve
   then answers GlyphPassCapacity for every deeper frame. *)
fun sized{n:pos}(size: int(n), maximum: int): GlyphSubstitutionStack =
    GlyphSubstitutionStack(
        mem_array_make_elt<GlyphSubstitutionFrame>(i2sz(size), glyph_substitution_frame_empty()),
        size,
        maximum
    )

implement glyph_substitution_stack_make(maximum) = let
    val bytes = g0uint2int_size_int(sizeof<GlyphSubstitutionFrame>)
    val limit = idiv(GLYPH_ALLOCATION_BYTES_LIMIT, imul(bytes, 2))
in
    if ilt(maximum, 1) orelse igt(maximum, limit) then
        sized(1, 0)
    else
        sized(airlock_pos(imin(maximum, 64)), maximum)
end

implement glyph_substitution_stack_get(stack, index) = let
    val+ GlyphSubstitutionStack(rows, n, maximum) = stack
    val k = airlock_int(index)
in
    if k < 0 then
        @{found = false, frame = glyph_substitution_frame_empty()}
    else if k < n then
        @{found = true, frame = arrayptr_get_at<GlyphSubstitutionFrame>(rows, i2sz(k))}
    else
        @{found = false, frame = glyph_substitution_frame_empty()}
end

implement glyph_substitution_stack_set(stack, index, value) = let
    val+ GlyphSubstitutionStack(rows, n, maximum) = stack
    val k = airlock_int(index)
in
    if k < 0 then
        false
    else if k < n then let
        val () = arrayptr_set_at<GlyphSubstitutionFrame>(rows, i2sz(k), value)
    in
        true
    end else
        false
end

implement glyph_substitution_stack_dispose(stack) = let
    val+ ~GlyphSubstitutionStack(rows, n, maximum) = stack
in
    mem_array_free(rows, i2sz(n))
end
