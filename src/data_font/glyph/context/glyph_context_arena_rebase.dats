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
            if id = ~1 andalso previous = chain.tail then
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
                if glyph_pass_ready(r.status) then
                    walk(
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
                else
                    @{status = r.status, chain = r.chain}
            end
        end
    end

implement glyph_context_arena_rebase(arena, chain, s, meta, insertion, remaining) = let
    val counted = glyph_context_arena_chain_count(arena, chain)
in
    if counted.valid then let
        val read = glyph_context_arena_insertion_valid(s, meta, insertion, remaining)
    in
        if glyph_pass_ready(read.status) then
            walk(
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
        else
            @{status = read.status, chain = chain}
    end else
        @{status = GlyphPassReference(), chain = chain}
end
