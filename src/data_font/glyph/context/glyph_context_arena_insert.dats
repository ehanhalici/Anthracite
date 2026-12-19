#include "data_font/glyph/context/glyph_context_arena_internal.hats"
#include "foundation/arith_strict.hats"

fun insert{n:nat} .<n>. (
    left: int(n),
    arena: &GlyphContextArena >> GlyphContextArena,
    node: I32,
    chain: GlyphContextChain,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextChainRead =
    if left = 0 then
        @{status = GlyphPassApplied(), chain = chain}
    else let
        val entry = glyph_context_arena_append(arena, node, remaining)
    in
        case+ entry.status of
        | GlyphPassApplied() => let
                val pushed = glyph_context_chain_push(arena, chain, entry.id)
            in
                case+ pushed.status of
                | GlyphPassApplied() =>
                    insert(left - 1, arena, glyph_context_succ(node), pushed.chain, remaining)
                | GlyphPassDomain() => @{status = pushed.status, chain = chain}
                | GlyphPassReference() => @{status = pushed.status, chain = chain}
                | GlyphPassCapacity() => @{status = pushed.status, chain = chain}
            end
        | GlyphPassDomain() => @{status = entry.status, chain = chain}
        | GlyphPassReference() => @{status = entry.status, chain = chain}
        | GlyphPassCapacity() => @{status = entry.status, chain = chain}
    end

implement glyph_context_arena_insert(arena, insertion, added, remaining) =
    insert(added, arena, insertion.first, glyph_context_chain_empty(), remaining)
