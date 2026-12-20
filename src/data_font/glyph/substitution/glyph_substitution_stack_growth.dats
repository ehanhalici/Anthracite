#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
#include "mem_array.hats"

(* The new table is at least as long as the old one, so every old row has a proven slot. *)
fn atleast{n,w:nat}(wanted: int(w), old: int(n)):<> [m:nat | m >= n] int(m) =
    if wanted >= old then wanted else old

(* min(x, max(needed, 2n)) for n < needed <= x: at least needed, so positive. *)
fn wanted{n,x,d:nat | n < d; d <= x}(
    count: int(n),
    maximum: int(x),
    needed: int(d)
):<> [w:pos] int(w) = let
    (* clamp: a stack of more than SZ_MAX rows cannot exist, so doubling stops there *)
    val twice = (
        if count <= SZ_MAX_VALUE then
            count + count
        else
            count
    ): Nat
in
    if needed >= twice then
        needed
    else if twice <= maximum then
        twice
    else
        maximum
end

(* reserve read the stack's n rows and maximum x and found n < needed <= x: the new length
   wanted is the new length. *)
fn grow{n,x,d:nat | n < d; d <= x}(
    stack: &GlyphSubstitutionStack >> GlyphSubstitutionStack,
    count: int(n),
    maximum: int(x),
    needed: int(d)
):<1> void = let
    val+ ~GlyphSubstitutionStack(rows, n, limit) = stack
    val size = atleast(wanted(count, maximum, needed), n)
    val target = mem_array_grow<GlyphSubstitutionFrame>(
        rows,
        i2sz(n),
        i2sz(size),
        glyph_substitution_frame_empty()
    )
in
    stack := GlyphSubstitutionStack(target, size, limit)
end

implement glyph_substitution_stack_reserve(stack, needed) = let
    val+ GlyphSubstitutionStack(rows, n, maximum) = stack
in
    if needed < 0 then
        GlyphPassCapacity()
    else if needed > maximum then
        GlyphPassCapacity()
    else if needed <= n then
        GlyphPassApplied()
    else let
        val () = grow(stack, n, maximum, needed)
    in
        GlyphPassApplied()
    end
end
