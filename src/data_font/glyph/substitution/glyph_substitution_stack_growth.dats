#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"
staload "mem.sats"
#include "mem_array.hats"

(* The new table is at least as long as the old one, so every old row has a proven slot. *)
fun atleast{n,w:nat}(wanted: int(w), old: int(n)): [m:nat | m >= n] int(m) =
    if wanted >= old then wanted else old

fun grow(stack: &GlyphSubstitutionStack >> GlyphSubstitutionStack, needed: int): void = let
    val+ ~GlyphSubstitutionStack(rows, n, maximum) = stack
    val size = atleast(airlock_pos(imin(maximum, imax(needed, imul(n, 2)))), n)
    val target = mem_array_grow<GlyphSubstitutionFrame>(
        rows,
        i2sz(n),
        i2sz(size),
        glyph_substitution_frame_empty()
    )
in
    stack := GlyphSubstitutionStack(target, size, maximum)
end

implement glyph_substitution_stack_reserve(stack, needed) = let
    val+ GlyphSubstitutionStack(rows, n, maximum) = stack
in
    if ilt(needed, 0) orelse igt(needed, maximum) then
        GlyphPassCapacity()
    else if ile(needed, n) then
        GlyphPassApplied()
    else let
        val () = grow(stack, needed)
    in
        GlyphPassApplied()
    end
end
