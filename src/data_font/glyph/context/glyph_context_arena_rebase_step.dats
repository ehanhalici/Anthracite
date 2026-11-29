#include "data_font/glyph/context/glyph_context_arena_internal.hats"
staload "data_font/glyph/context/glyph_context_arena_rebase_work.sats"

implement glyph_context_arena_remove(arena, chain, id, previous, next) =
    if glyph_context_chain_join(arena, previous, next) then @{
        status = GlyphPassApplied(),
        chain = @{
            head = if ieq(chain.head, id) then next else chain.head,
            tail =
                if ieq(chain.tail, id) then
                    previous
                else
                    chain.tail,
            count = isub(chain.count, 1)
        }
    } else
        @{status = GlyphPassReference(), chain = chain}

implement glyph_context_arena_splice(arena, chain, id, next, inserted) =
    if glyph_context_arena_link(arena, id, inserted.head)
        andalso glyph_context_arena_link(arena, inserted.tail, next)
    then @{
        status = GlyphPassApplied(),
        chain = @{
            head = chain.head,
            tail =
                if ieq(chain.tail, id) then
                    inserted.tail
                else
                    chain.tail,
            count = iadd(chain.count, inserted.count)
        }
    } else
        @{status = GlyphPassReference(), chain = chain}

(* A failed link leaves the chain as it was and reports through the step status. *)
fun removed(
    r: GlyphContextChainRead,
    previous: int,
    chain: GlyphContextChain
): GlyphContextRebaseStep =
    case+ r.status of
    | GlyphPassApplied() => @{status = r.status, previous = previous, chain = r.chain}
    | GlyphPassDomain() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassReference() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassCapacity() => @{status = r.status, previous = previous, chain = chain}

fun spliced(
    r: GlyphContextChainRead,
    previous: int,
    chain: GlyphContextChain
): GlyphContextRebaseStep =
    case+ r.status of
    | GlyphPassApplied() => @{status = r.status, previous = previous, chain = r.chain}
    | GlyphPassDomain() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassReference() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassCapacity() => @{status = r.status, previous = previous, chain = chain}

fun insert(
    arena: &GlyphContextArena >> GlyphContextArena,
    chain: GlyphContextChain,
    id: int,
    next: int,
    insertion: GlyphContextInsertion,
    remaining: &int >> int
): GlyphContextRebaseStep = let
    val r = glyph_context_arena_insert(arena, insertion, remaining)
in
    case+ r.status of
    | GlyphPassApplied() =>
        spliced(glyph_context_arena_splice(arena, chain, id, next, r.chain), r.chain.tail, chain)
    | GlyphPassDomain() => @{status = r.status, previous = id, chain = chain}
    | GlyphPassReference() => @{status = r.status, previous = id, chain = chain}
    | GlyphPassCapacity() => @{status = r.status, previous = id, chain = chain}
end

implement glyph_context_arena_rebase_step(
    arena,
    chain,
    s,
    meta,
    id,
    previous,
    next,
    insertion,
    remaining
) = let
    val row = glyph_context_arena_row(arena, id)
    val node = row.value
in
    if not(row.found) orelse ilt(node, 0) orelse ige(node, meta.used) then
        @{status = GlyphPassReference(), previous = previous, chain = chain}
    else
        case+ glyph_storage_node(s, node) of
        | @{found = false, at = _} => @{
                status = GlyphPassReference(),
                previous = previous,
                chain = chain
            }
        | @{found = true, at = at} => let
                val links = glyph_storage_links(s, at)
            in
                case+ links.life of
                | GlyphRemoved() => removed(
                        glyph_context_arena_remove(arena, chain, id, previous, next),
                        previous,
                        chain
                    )
                | GlyphVacant() => @{
                        status = GlyphPassReference(),
                        previous = previous,
                        chain = chain
                    }
                | GlyphLive() =>
                    if ieq(node, insertion.node) andalso igt(insertion.added, 0) then
                        insert(arena, chain, id, next, insertion, remaining)
                    else
                        @{status = GlyphPassApplied(), previous = id, chain = chain}
            end
end
