#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"

(* The new table is at least as long as the old one, so every old row has a proven slot. *)
fun atleast{n,w:nat}(wanted: int(w), old: int(n)): [m:nat | m >= n] int(m) =
    if wanted >= old then wanted else old

fun grow(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    needed: int
): void = let
    val+ ~GlyphPositionLookupGraphStack(rows, n, maximum) = stack
    val size = atleast(airlock_pos(imin(maximum, imax(needed, imul(n, 2)))), n)
    val target = mem_array_grow<GlyphPositionLookupGraphFrame>(
        rows,
        i2sz(n),
        i2sz(size),
        glyph_position_lookup_graph_empty()
    )
in
    stack := GlyphPositionLookupGraphStack(target, size, maximum)
end

implement glyph_position_lookup_graph_stack_reserve(stack, needed) = let
    val+ GlyphPositionLookupGraphStack(rows, n, maximum) = stack
in
    if ilt(needed, 0) orelse igt(needed, maximum) then
        PositionCapacity()
    else if ile(needed, n) then
        PositionReady()
    else let
        val () = grow(stack, needed)
    in
        PositionReady()
    end
end
