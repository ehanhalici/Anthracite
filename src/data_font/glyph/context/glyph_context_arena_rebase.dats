#include "data_font/glyph/context/glyph_context_arena_internal.hats"
staload "data_font/glyph/context/glyph_context_arena_rebase_work.sats"

fun walk{n,k:nat} .<k>. (
    left: int(k),
    arena: &GlyphContextArena >> GlyphContextArena,
    chain: GlyphContextChain,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    id: int,
    previous: int,
    insertion: GlyphContextInsertion,
    remaining: &int >> int
): GlyphContextChainRead =
    if left = 0 then @{
        status =
            if ieq(id, ~1) andalso ieq(previous, chain.tail) then
                GlyphPassApplied()
            else
                GlyphPassReference(),
        chain = chain
    } else let
        val row = glyph_context_arena_row(arena, id)
    in
        if not(row.found) then
            @{status = GlyphPassReference(), chain = chain}
        else if ile(remaining, 0) then
            @{status = GlyphPassCapacity(), chain = chain}
        else let
            val () = remaining := isub(remaining, 1)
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
                remaining
            )
        in
            case+ r.status of
            | GlyphPassApplied() =>
                walk(left - 1, arena, r.chain, s, meta, next, r.previous, insertion, remaining)
            | GlyphPassDomain() => @{status = r.status, chain = r.chain}
            | GlyphPassReference() => @{status = r.status, chain = r.chain}
            | GlyphPassCapacity() => @{status = r.status, chain = r.chain}
        end
    end

implement glyph_context_arena_rebase(arena, chain, s, meta, insertion, remaining) =
    if not(glyph_context_arena_chain_valid(arena, chain)) then
        @{status = GlyphPassReference(), chain = chain}
    else
        case+ glyph_context_arena_insertion_valid(s, meta, insertion, remaining) of
        | GlyphPassApplied() => let
                val count = airlock_int(chain.count)
            in
                if count < 0 then let
                    val () =
                        println!("event=glyph_context_rebase status=rejected reason=negative_count")
                in
                    @{status = GlyphPassReference(), chain = chain}
                end else
                    walk(count, arena, chain, s, meta, chain.head, ~1, insertion, remaining)
            end
        | GlyphPassDomain() => @{status = GlyphPassDomain(), chain = chain}
        | GlyphPassReference() => @{status = GlyphPassReference(), chain = chain}
        | GlyphPassCapacity() => @{status = GlyphPassCapacity(), chain = chain}
