#include "data_font/glyph/context/glyph_context_arena_internal.hats"
staload "data_font/glyph/context/glyph_context_arena_rebase_work.sats"

(* The slot an end of the chain moves to when it is the slot id: the replacement, else itself. *)
fun moved{i,r,e:int}(tip: int(e), id: int(i), replacement: int(r)): [m:int] int(m) =
    if ieq(tip, id) then replacement else tip

(* The chain without the slot id: an end that was id moves to its neighbour. *)
fun without{i,p,j:int}(
    chain: GlyphContextChain,
    id: int(i),
    previous: int(p),
    next: int(j)
): GlyphContextChain = let
    val head = moved(chain.head, id, next)
    val tail = moved(chain.tail, id, previous)
in
    @{head = head, tail = tail, count = isub(chain.count, 1)}
end

implement glyph_context_arena_remove(arena, chain, id, previous, next) =
    if glyph_context_chain_join(arena, previous, next) then
        @{status = GlyphPassApplied(), chain = without(chain, id, previous, next)}
    else
        @{status = GlyphPassReference(), chain = chain}

(* The chain with inserted spliced in after id: the tail moves when id was the tail. *)
fun with_inserted{i:int}(
    chain: GlyphContextChain,
    id: int(i),
    inserted: GlyphContextChain
): GlyphContextChain = let
    val tail = moved(chain.tail, id, inserted.tail)
in
    @{head = chain.head, tail = tail, count = iadd(chain.count, inserted.count)}
end

implement glyph_context_arena_splice(arena, chain, id, next, inserted) =
    if glyph_context_arena_link(arena, id, inserted.head)
        andalso glyph_context_arena_link(arena, inserted.tail, next)
    then
        @{status = GlyphPassApplied(), chain = with_inserted(chain, id, inserted)}
    else
        @{status = GlyphPassReference(), chain = chain}

(* A failed link leaves the chain as it was and reports through the step status. *)
fun removed{p:int}(
    r: GlyphContextChainRead,
    previous: int(p),
    chain: GlyphContextChain
): GlyphContextRebaseStep =
    case+ r.status of
    | GlyphPassApplied() => @{status = r.status, previous = previous, chain = r.chain}
    | GlyphPassDomain() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassReference() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassCapacity() => @{status = r.status, previous = previous, chain = chain}

fun spliced{p:int}(
    r: GlyphContextChainRead,
    previous: int(p),
    chain: GlyphContextChain
): GlyphContextRebaseStep =
    case+ r.status of
    | GlyphPassApplied() => @{status = r.status, previous = previous, chain = r.chain}
    | GlyphPassDomain() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassReference() => @{status = r.status, previous = previous, chain = chain}
    | GlyphPassCapacity() => @{status = r.status, previous = previous, chain = chain}

fun insert{a:nat}{i,j:int}(
    arena: &GlyphContextArena >> GlyphContextArena,
    chain: GlyphContextChain,
    id: int(i),
    next: int(j),
    insertion: GlyphContextInsertion,
    added: int(a),
    remaining: &int >> int
): GlyphContextRebaseStep = let
    val r = glyph_context_arena_insert(arena, insertion, added, remaining)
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
    added,
    remaining
) = let
    val row = glyph_context_arena_row(arena, id)
    val node = row.value
in
    if not(row.found) orelse ilt(node, 0) orelse ige(node, meta.used) then
        @{status = GlyphPassReference(), previous = previous, chain = chain}
    else let
        val stored = glyph_storage_node(s, node)
    in
        if stored.found then let
            val links = glyph_storage_links(s, stored.at)
        in
            case+ links.life of
            | GlyphRemoved() => removed(
                    glyph_context_arena_remove(arena, chain, id, previous, next),
                    previous,
                    chain
                )
            | GlyphVacant() => @{status = GlyphPassReference(), previous = previous, chain = chain}
            | GlyphLive() =>
                if ieq(node, insertion.node) andalso added > 0 then
                    insert(arena, chain, id, next, insertion, added, remaining)
                else
                    @{status = GlyphPassApplied(), previous = id, chain = chain}
        end else
            @{status = GlyphPassReference(), previous = previous, chain = chain}
    end
end
