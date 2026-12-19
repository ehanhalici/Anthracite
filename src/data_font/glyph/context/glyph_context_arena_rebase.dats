#include "data_font/glyph/context/glyph_context_arena_internal.hats"
staload "data_font/glyph/context/glyph_context_arena_rebase_work.sats"

fun walk{n,k,a:nat}{i,p:int} .<k>. (
    left: int(k),
    arena: &GlyphContextArena >> GlyphContextArena,
    chain: GlyphContextChain,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    id: int(i),
    previous: int(p),
    insertion: GlyphContextInsertion,
    added: int(a),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextChainRead =
    if left = 0 then @{
        status =
            if id = ~1 andalso ieq(previous, chain.tail) then
                GlyphPassApplied()
            else
                GlyphPassReference(),
        chain = chain
    } else let
        val row = glyph_context_arena_row(arena, id)
    in
        if not(row.found) then
            @{status = GlyphPassReference(), chain = chain}
        else let
            val steps = remaining
        in
            if steps <= 0 then
                @{status = GlyphPassCapacity(), chain = chain}
            else let
                val () = remaining := steps - 1
                val next = row.next
                val r = glyph_context_arena_rebase_step(
                    arena,
                    chain,
                    s,
                    meta,
                    id,
                    previous,
                    next,
                    insertion,
                    added,
                    remaining
                )
            in
                case+ r.status of
                | GlyphPassApplied() => walk(
                        left - 1,
                        arena,
                        r.chain,
                        s,
                        meta,
                        next,
                        r.previous,
                        insertion,
                        added,
                        remaining
                    )
                | GlyphPassDomain() => @{status = r.status, chain = r.chain}
                | GlyphPassReference() => @{status = r.status, chain = r.chain}
                | GlyphPassCapacity() => @{status = r.status, chain = r.chain}
            end
        end
    end

implement glyph_context_arena_rebase(arena, chain, s, meta, insertion, remaining) = let
    val counted = glyph_context_arena_chain_count(arena, chain)
in
    if counted.valid then let
        val read = glyph_context_arena_insertion_valid(s, meta, insertion, remaining)
    in
        case+ read.status of
        | GlyphPassApplied() => walk(
                counted.count,
                arena,
                chain,
                s,
                meta,
                chain.head,
                ~1,
                insertion,
                read.added,
                remaining
            )
        | GlyphPassDomain() => @{status = GlyphPassDomain(), chain = chain}
        | GlyphPassReference() => @{status = GlyphPassReference(), chain = chain}
        | GlyphPassCapacity() => @{status = GlyphPassCapacity(), chain = chain}
    end else
        @{status = GlyphPassReference(), chain = chain}
end
