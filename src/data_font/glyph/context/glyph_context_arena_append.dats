#include "data_font/glyph/context/glyph_context_arena_internal.hats"
#include "foundation/arith_strict.hats"
#include "mem_array.hats"

(* The slots with room for one more: a full array doubles, up to the arena's maximum. *)
fn roomy{l:addr}{u,c,m:nat | u <= c; c <= m; u < m; m <= GLYPH_CONTEXT_SLOTS_MAX}(
    cells: arrayptr(GlyphContextCell, l, c),
    used: int(u),
    capacity: int(c),
    maximum: int(m)
):<1> [l2:addr][c2:nat | u < c2; c2 <= m] @(arrayptr(GlyphContextCell, l2, c2), int(c2)) =
    if used < capacity then
        @(cells, capacity)
    else let
        val wider = min(maximum, 2 * capacity + 1)
        val grown = mem_array_grow<GlyphContextCell>(
            cells,
            i2sz(capacity),
            i2sz(wider),
            glyph_context_cell_empty()
        )
    in
        @(grown, wider)
    end

(* In place: the arena keeps its box, the slot takes the first free cell. *)
fn append{n:nat}{s:pos | s <= OT_WORK_MAX}(
    arena: &GlyphContextArena >> GlyphContextArena,
    node: int(n),
    steps: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextSlot = let
    val+ @GlyphContextArena(cells, used, capacity, maximum) = arena
    val id = used
in
    if id < maximum then let
        val @(roomier, size) = roomy(cells, id, capacity, maximum)
        val () = arrayptr_set_at<GlyphContextCell>(roomier, i2sz(id), @{value = node, next = ~1})
        val () = cells := roomier
        and () = used := id + 1
        and () = capacity := size
        prval () = fold@(arena)
        val () = remaining := steps - 1
    in
        @{status = GlyphPassApplied(), id = id}
    end else let
        prval () = fold@(arena)
    in
        @{status = GlyphPassCapacity(), id = ~1}
    end
end

implement glyph_context_arena_append(arena, node, remaining) = let
    val steps = remaining
in
    if node < 0 then
        @{status = GlyphPassReference(), id = ~1}
    else if steps <= 0 then
        @{status = GlyphPassCapacity(), id = ~1}
    else
        append(arena, node, steps, remaining)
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

implement glyph_context_cell_empty() = @{value = 0, next = ~1}

implement glyph_context_chain_empty() = @{head = ~1, tail = ~1, count = 0}

(* The first slot of a chain is its head and its tail. *)
fn joined{i:int}(chain: GlyphContextChain, id: int(i)):<1> GlyphContextChain = let
    val count = glyph_context_succ(chain.count)
in
    if chain.count = 0 then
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
    if previous = ~1 then
        true
    else
        glyph_context_arena_link(arena, previous, next)
