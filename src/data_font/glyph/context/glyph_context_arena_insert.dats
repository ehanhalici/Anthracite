#include "data_font/glyph/context/glyph_context_arena_internal.hats"
#include "foundation/arith_strict.hats"

fun insert{n:nat} .<n>. (
    left: int(n),
    arena: &GlyphContextArena >> GlyphContextArena,
    node: Nat,
    chain: GlyphContextChain,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextChainRead =
    if left = 0 then
        @{status = GlyphPassApplied(), chain = chain}
    else let
        val entry = glyph_context_arena_append(arena, node, remaining)
    in
        if not(glyph_pass_ready(entry.status)) then
            @{status = entry.status, chain = chain}
        else let
            val pushed = glyph_context_chain_push(arena, chain, entry.id)
        in
            if glyph_pass_ready(pushed.status) then
                insert(left - 1, arena, glyph_context_succ(node), pushed.chain, remaining)
            else
                @{status = pushed.status, chain = chain}
        end
    end

implement glyph_context_arena_insert(arena, insertion, added, remaining) =
    insert(added, arena, insertion.first, glyph_context_chain_empty(), remaining)
