#include "font/glyph/context/glyph_context_arena_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun rejected(s: GlyphPassStatus): bool =
    case+ s of
    | GlyphPassCapacity() => true
    | GlyphPassContextSet() => true
    | GlyphPassContextRule() => true
    | GlyphPassContextAction() => true
    | GlyphPassSequence() => true
    | GlyphPassLigatureTable() => true
    | GlyphPassLigatureOffset() => true
    | GlyphPassLigatureRule() => true
    | GlyphPassReference() => true
    | GlyphPassDomain() => false
    | GlyphPassApplied() => false

fun append(arena: &GlyphContextArena >> GlyphContextArena): Nat = let
    var remaining: WorkLeft = 4
    val a = glyph_context_arena_append(arena, 2, remaining)
    val c = glyph_context_arena_append(arena, 3, remaining)
    val overflow = glyph_context_arena_append(arena, 4, remaining)
    val first = glyph_context_chain_push(arena, glyph_context_chain_empty(), a.id)
    val second = glyph_context_chain_push(arena, first.chain, c.id)
    val chain = second.chain
    val badIndex = glyph_context_arena_node_t(arena, chain, 2, remaining)
    val () = remaining := 0
    val limited = glyph_context_arena_node_t(arena, chain, 0, remaining)
    val ok =
        reverse_pass_ready(a.status)
            andalso reverse_pass_ready(c.status)
            andalso reverse_pass_ready(first.status)
            andalso reverse_pass_ready(second.status)
            andalso rejected(overflow.status)
            andalso rejected(badIndex.status)
            andalso rejected(limited.status)
in
    if ok then 0 else 1
end

fun reference(arena: &GlyphContextArena >> GlyphContextArena): Nat = let
    var errors: Nat = 0
    and remaining: WorkLeft = 32
    val r = reverse_pass_run(2, errors)
    val+ GlyphRun(phase, meta, s) = r
    val bad = glyph_context_arena_rebase(
        arena,
        @{head = 0, tail = 1, count = SIGNED_INT_MAX_VALUE},
        s,
        meta,
        @{node = 0, first = 0, added = 0},
        remaining
    )
    val insert = glyph_context_arena_rebase(
        arena,
        @{head = 0, tail = 1, count = 2},
        s,
        meta,
        @{node = 0, first = SIGNED_INT_MAX_VALUE, added = 2},
        remaining
    )
    val linked = glyph_context_arena_link(arena, 1, 0)
    val cycle = glyph_context_arena_rebase(
        arena,
        @{head = 0, tail = 1, count = 2},
        s,
        meta,
        @{node = 0, first = 0, added = 0},
        remaining
    )
    val () = glyph_run_dispose(r)
in
    (errors
        + test_miss(linked
            andalso rejected(bad.status)
            andalso rejected(insert.status)
            andalso rejected(cycle.status)))
end

implement context_arena_rejections() = let
    var arena: GlyphContextArena = glyph_context_arena_make(2)
    val errors = append(arena) + reference(arena)
    val () = glyph_context_arena_reset(arena)
    var remaining: WorkLeft = 1
    val first = glyph_context_arena_append(arena, 9, remaining)
    val reset = reverse_pass_ready(first.status) andalso ieq(first.id, 0) andalso ieq(remaining, 0)
    val () = glyph_context_arena_dispose(arena)
in
    (errors + test_miss(reset))
end
