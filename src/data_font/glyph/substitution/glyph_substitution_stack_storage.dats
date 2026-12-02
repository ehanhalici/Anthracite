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

(* A depth of the stack of n frames: present, with its proven row, or absent. *)
typedef Slot(n:int) = [b:bool][i:int | (b && i >= 0 && i < n) || (~b && i == 0)] @{
    present = bool(b),
    at = int(i)
}

(* The one gate of a plain depth into the rows: negative or past the last frame is absent. *)
fun slot{n:nat}(n: int(n), index: int): Slot(n) = let
    val k = airlock_int(index)
in
    if k < 0 then
        @{present = false, at = 0}
    else if k < n then
        @{present = true, at = k}
    else
        @{present = false, at = 0}
end

implement glyph_substitution_stack_get(stack, index) = let
    val+ GlyphSubstitutionStack(rows, n, maximum) = stack
    val row = slot(n, index)
in
    if row.present then
        arrayptr_get_at<GlyphSubstitutionFrame>(rows, i2sz(row.at))
    else
        glyph_substitution_frame_missing()
end

implement glyph_substitution_stack_set(stack, index, value) = let
    val+ GlyphSubstitutionStack(rows, n, maximum) = stack
    val row = slot(n, index)
in
    if row.present then let
        val () = arrayptr_set_at<GlyphSubstitutionFrame>(rows, i2sz(row.at), value)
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
