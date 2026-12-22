#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
#include "mem_array.hats"

(* A nesting maximum outside 1..limit leaves a one-frame stack that admits no nesting: glyph_substitution_stack_reserve
   then answers GlyphPassCapacity for every deeper frame. *)
fn sized{n:pos | n <= SZ_MAX}(size: int(n), maximum: Sz):<1> GlyphSubstitutionStack =
    GlyphSubstitutionStack(
        mem_array_make_elt<GlyphSubstitutionFrame>(i2sz(size), glyph_substitution_frame_empty()),
        size,
        maximum
    )

(* clamp: a frame has a size; a zero one admits no stack, as an exhausted limit does *)
fn admitted(maximum: Nat):<> bool = let
    val per = sizeof<GlyphSubstitutionFrame> +sizeof<GlyphSubstitutionFrame>
in
    if per > 0 then
        g0int2uint_int_size(maximum) <= i2sz(GLYPH_ALLOCATION_BYTES_LIMIT) / per
    else
        false
end

(* The stack starts with min(maximum, 64) frames: a maximum below 65 is its own size, a larger one 64. *)
fn started{k:int | ~1 <= k; k < 65}(first: int(k), maximum: Sz):<1> GlyphSubstitutionStack =
    if first > 0 then
        sized(first, maximum)
    else
        sized(64, maximum)

implement glyph_substitution_stack_make(maximum) =
    if ilt(maximum, 1) then
        sized(1, 0)
    else if not(admitted(maximum)) then
        sized(1, 0)
    else
        started(glyph_substitution_index_below(65, maximum), maximum)

(* A depth of the stack of n frames: present, with its proven row, or absent. *)
typedef Slot(n:int) = [b:bool][i:int | (b && i >= 0 && i < n) || (~b && i == 0)] @{
    present = bool(b),
    at = int(i)
}

(* A plain depth into the rows: negative or past the last frame is absent. *)
fn slot{n:nat}(n: int(n), index: Nat):<> Slot(n) = let
    val k = glyph_substitution_index_below(n, index)
in
    if k >= 0 then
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
