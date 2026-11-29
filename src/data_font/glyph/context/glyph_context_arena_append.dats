#include "data_font/glyph/context/glyph_context_arena_internal.hats"

(* Growth is the only place the capacity changes: bufn_reserve states that the new capacity
   holds 8*(u+1) bytes, so the rows written afterwards are proven. *)
fun grow{c,u:nat | 8 * u <= c}(
    rows: BufN(c),
    used: int(u)
): [c2:nat | 8 * u + 8 <= c2] BufN(c2) = let
    var grown: BufN(c) = rows
    val () = bufn_reserve(grown, 8 * used + 8)
in
    grown
end

fun write(
    arena: &GlyphContextArena >> GlyphContextArena,
    node: int,
    remaining: &int >> int
): GlyphContextSlot = let
    val+ ~GlyphContextArena(rows0, used, maximum) = arena
    val rows = grow(rows0, used)
    val () = bufn_set32(rows, used + used, node)
    and () = bufn_set32(rows, used + used + 1, ~1)
    val () = bufn_set_len(rows, 8 * used + 8)
    val () = remaining := isub(remaining, 1)
    val () = arena := GlyphContextArena(rows, used + 1, maximum)
in
    @{status = GlyphPassApplied(), id = used}
end

implement glyph_context_arena_append(arena, node, remaining) = let
    val+ GlyphContextArena(rows, used, maximum) = arena
in
    if ilt(node, 0) then
        @{status = GlyphPassReference(), id = ~1}
    else if ige(used, maximum) orelse ile(remaining, 0) then
        @{status = GlyphPassCapacity(), id = ~1}
    else
        write(arena, node, remaining)
end

implement glyph_context_chain_empty() = @{head = ~1, tail = ~1, count = 0}

implement glyph_context_chain_push(arena, chain, id) =
    if glyph_context_chain_join(arena, chain.tail, id) then
        @{
            status = GlyphPassApplied(),
            chain = @{
                head = if ieq(chain.count, 0) then id else chain.head,
                tail = id,
                count = iadd(chain.count, 1)
            }
        }
    else
        @{status = GlyphPassReference(), chain = chain}

implement glyph_context_chain_join(arena, previous, next) =
    if ieq(previous, ~1) then
        true
    else
        glyph_context_arena_link(arena, previous, next)
