#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"

(* The new table is at least as long as the old one, so every old row has a proven slot. *)
fn atleast{n,w:nat}(wanted: int(w), old: int(n)):<> [m:nat | m >= n] int(m) =
    if wanted >= old then wanted else old

fn grow(
    stack: &GlyphPositionLookupGraphStack >> GlyphPositionLookupGraphStack,
    needed: int
):<1> void = let
    val+ ~GlyphPositionLookupGraphStack(rows, n, maximum) = stack
    (* clamp: a stack of more than SZ_MAX rows cannot exist, so doubling stops there *)
    val twice: [t:nat] int(t) = if n <= SZ_MAX_VALUE then n + n else n
    val size = atleast(airlock_pos(min(maximum, max(needed, twice))), n)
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
