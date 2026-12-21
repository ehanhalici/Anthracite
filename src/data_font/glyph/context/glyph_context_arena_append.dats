#include "data_font/glyph/context/glyph_context_arena_internal.hats"
#include "foundation/arith_strict.hats"

(* Growth is the only place the capacity changes: bufn_reserve states that the new capacity
   holds 8*(u+1) bytes, so the rows written afterwards are proven. *)
fn grow{c,u:nat | 8 * u <= c; c <= SZ_MAX}(
    rows: BufN(c),
    used: int(u)
):<1> [c2:nat | 8 * u + 8 <= c2; c2 <= SZ_MAX] BufN(c2) = let
    var grown: BufN(c) = rows
    val () = bufn_reserve(grown, 8 * used + 8)
in
    grown
end

fn write{s:pos | s <= OT_WORK_MAX}(
    arena: &GlyphContextArena >> GlyphContextArena,
    node: GlyphLinkId,
    steps: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextSlot = let
    val+ ~GlyphContextArena(rows0, used, maximum) = arena
    val rows = grow(rows0, used)
    val () = bufn_set32(rows, used + used, node)
    and () = bufn_set32(rows, used + used + 1, ~1)
    val () = bufn_set_len(rows, 8 * used + 8)
    val () = remaining := steps - 1
    val () = arena := GlyphContextArena(rows, used + 1, maximum)
in
    @{status = GlyphPassApplied(), id = used}
end

implement glyph_context_arena_append(arena, node, remaining) = let
    val+ GlyphContextArena(rows, used, maximum) = arena
    val steps = remaining
in
    if ilt(node, 0) then
        @{status = GlyphPassReference(), id = ~1}
    else if ige(used, maximum) then
        @{status = GlyphPassCapacity(), id = ~1}
    else if steps <= 0 then
        @{status = GlyphPassCapacity(), id = ~1}
    else
        write(arena, node, steps, remaining)
end

(* clamp: node ids and chain counts count slots of an arena that fits SZ_MAX; they stop at the int ceiling *)
implement glyph_context_succ(n) = if n < SIGNED_INT_MAX_VALUE then n + 1 else n

(* clamp: a count below zero cannot occur (the rebase gate proves it a natural); it stops at 0 *)
implement glyph_context_pred(n) = if n > 0 then n - 1 else n

(* clamp: a negative addend cannot occur (counts are naturals); the sum stops at the int ceiling *)
implement glyph_context_sum(a, b) =
    if b <= 0 then
        a
    else if a <= SIGNED_INT_MAX_VALUE - b then
        a + b
    else
        SIGNED_INT_MAX_VALUE

implement glyph_context_chain_empty() = @{head = ~1, tail = ~1, count = 0}

(* The first slot of a chain is its head and its tail. *)
fn joined{i:int}(chain: GlyphContextChain, id: int(i)):<1> GlyphContextChain = let
    val count = glyph_context_succ(chain.count)
in
    if ieq(chain.count, 0) then
        @{head = id, tail = id, count = count}
    else
        @{head = chain.head, tail = id, count = count}
end

implement glyph_context_chain_push(arena, chain, id) =
    if glyph_context_chain_join(arena, chain.tail, id) then
        @{status = GlyphPassApplied(), chain = joined(chain, id)}
    else
        @{status = GlyphPassReference(), chain = chain}

implement glyph_context_chain_join(arena, previous, next) =
    if ieq(previous, ~1) then
        true
    else
        glyph_context_arena_link(arena, previous, next)
