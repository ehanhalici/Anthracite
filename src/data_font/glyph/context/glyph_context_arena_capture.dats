#include "data_font/glyph/context/glyph_context_arena_internal.hats"

(* The node of the step with left still to take is count - left: the window is read in order. *)
fun capture{c,l:nat | l <= c; c <= SZ_MAX} .<l>. (
    left: int(l),
    count: int(c),
    arena: &GlyphContextArena >> GlyphContextArena,
    w: !GlyphContextWindow,
    span: GlyphWindowSpan,
    chain: GlyphContextChain,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextChainRead =
    if left = 0 then
        @{status = GlyphPassApplied(), chain = chain}
    else let
        val node = glyph_window_node(w, span, count - left)
        val entry = glyph_context_arena_append(arena, node, remaining)
    in
        case+ entry.status of
        | GlyphPassApplied() => let
                val pushed = glyph_context_chain_push(arena, chain, entry.id)
            in
                case+ pushed.status of
                | GlyphPassApplied() =>
                    capture(left - 1, count, arena, w, span, pushed.chain, remaining)
                | GlyphPassDomain() => @{status = pushed.status, chain = chain}
                | GlyphPassReference() => @{status = pushed.status, chain = chain}
                | GlyphPassCapacity() => @{status = pushed.status, chain = chain}
            end
        | GlyphPassDomain() => @{status = entry.status, chain = chain}
        | GlyphPassReference() => @{status = entry.status, chain = chain}
        | GlyphPassCapacity() => @{status = entry.status, chain = chain}
    end

implement glyph_context_arena_capture(arena, w, span, count, remaining) = let
    val c = airlock_int(count)
in
    if c < 1 then let
        val () = println!("event=glyph_context_capture status=rejected reason=count_below_one")
    in
        @{status = GlyphPassReference(), chain = glyph_context_chain_empty()}
    end else if c > span.input then let
        val () = println!("event=glyph_context_capture status=rejected reason=count_above_input")
    in
        @{status = GlyphPassReference(), chain = glyph_context_chain_empty()}
    end else
        capture(c, c, arena, w, span, glyph_context_chain_empty(), remaining)
end

fun walk{n:nat}{i:int} .<n>. (
    left: int(n),
    arena: !GlyphContextArena,
    id: int(i),
    remaining: &WorkLeft >> WorkLeft
):<!wrt> GlyphContextNode = let
    val row = glyph_context_arena_row(arena, id)
in
    if not(row.found) then
        @{status = GlyphPassReference(), node = ~1}
    else let
        val steps = remaining
    in
        if steps <= 0 then
            @{status = GlyphPassCapacity(), node = ~1}
        else let
            val () = remaining := steps - 1
        in
            if left = 0 then
                @{status = GlyphPassApplied(), node = row.value}
            else
                walk(left - 1, arena, row.next, remaining)
        end
    end
end

implement glyph_context_arena_node(arena, chain, index, remaining) = let
    val i = airlock_int(index)
in
    if i < 0 then let
        val () = println!("event=glyph_context_node status=rejected reason=negative_index")
    in
        @{status = GlyphPassReference(), node = ~1}
    end else if ige(index, chain.count) then let
        val () = println!("event=glyph_context_node status=rejected reason=index_past_chain")
    in
        @{status = GlyphPassReference(), node = ~1}
    end else
        walk(i, arena, chain.head, remaining)
end
