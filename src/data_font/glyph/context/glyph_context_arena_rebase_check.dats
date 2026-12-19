#include "data_font/glyph/context/glyph_context_arena_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/context/glyph_context_arena_rebase_work.sats"

fn unnamed():<> GlyphContextChainCount = @{valid = false, count = 0}

(* A chain that names slots of the arena has a natural count: the one place the plain count is
   parsed. An empty chain has no ends; a longer one at most one slot per used row, both ends
   slots. *)
implement glyph_context_arena_chain_count(arena, chain) = let
    val+ GlyphContextArena(rows, used, maximum) = arena
    val k = airlock_int(chain.count)
in
    if k = 0 then (
        if chain.head = ~1 andalso chain.tail = ~1 then
            @{valid = true, count = 0}
        else
            unnamed()
    ) else if k <= 0 then
        unnamed()
    else if k <= used
        andalso glyph_context_arena_valid(arena, chain.head)
        andalso glyph_context_arena_valid(arena, chain.tail)
    then
        @{valid = true, count = k}
    else
        unnamed()
end

fun check{n,k:nat} .<k>. (
    left: int(k),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: I32,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus =
    if left = 0 then
        GlyphPassApplied()
    else let
        val steps = remaining
    in
        if steps <= 0 then
            GlyphPassCapacity()
        else let
            val () = remaining := steps - 1
            val live = glyph_run_live(s, meta, node)
        in
            if live.found then
                check(left - 1, s, meta, glyph_context_succ(node), remaining)
            else
                GlyphPassReference()
        end
    end

(* The inserted nodes lie inside the run and are all live; the first one's anchor too. *)
fn insertion_range{n,a:nat}(
    s: !GlyphStorage(n),
    meta0: GlyphRunMeta,
    insertion: GlyphContextInsertion,
    added: int(a),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus = let
    var meta: GlyphRunMeta = meta0
    val first = insertion.first
in
    if first < 0 then
        GlyphPassReference()
    else if first > meta.used then
        GlyphPassReference()
    else if added > meta.used - first then
        GlyphPassReference()
    else if added <= 0 then
        check(added, s, meta, insertion.first, remaining)
    else let
        val anchor = glyph_run_live(s, meta, insertion.node)
    in
        if anchor.found then
            check(added, s, meta, insertion.first, remaining)
        else
            GlyphPassReference()
    end
end

implement glyph_context_arena_insertion_valid(s, meta, insertion, remaining) = let
    val added = airlock_int(insertion.added)
in
    if added < 0 then let
        val () = println!("event=glyph_context_insertion status=rejected reason=negative_added")
    in
        @{status = GlyphPassReference(), added = 0}
    end else
        @{status = insertion_range(s, meta, insertion, added, remaining), added = added}
end
