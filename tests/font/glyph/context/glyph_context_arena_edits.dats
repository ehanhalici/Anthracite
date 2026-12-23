#include "font/glyph/context/glyph_context_arena_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
#include "font/glyph/run/glyph_run_ligate.hats"

fun glyph_window_gather_limits_t_bound{n:nat}{nb:nat}(
    b: !BufN(nb),
    m: !GlyphMetadata,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    options: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    limits: OtContextLimits,
    remaining: &WorkLeft >> WorkLeft
): GlyphWindowSpan = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
    var meta2: GlyphRunMeta = meta
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_window_gather_limits(b, inner_, s, meta2, options, node, w, limits, remaining)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_window_gather_limits(b, h_, s, meta2, options, node, w, limits, remaining)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_window_gather_limits_t{n:nat}(
    b: !Buf,
    m: !GlyphMetadata,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    options: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    limits: OtContextLimits,
    remaining: &WorkLeft >> WorkLeft
): GlyphWindowSpan = let
    val () = buf_index_borrow(b)
    val r = glyph_window_gather_limits_t_bound(b, m, s, meta, options, node, w, limits, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun captured{n:nat}(
    arena: &GlyphContextArena >> GlyphContextArena,
    w: !GlyphContextWindow,
    m: !GlyphMetadata,
    b: !Buf,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    at: GlyphNode(n),
    count: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
): GlyphContextChainRead = let
    val span = glyph_window_gather_limits_t(
        b,
        m,
        s,
        meta,
        @{flags = ligation_test_flags(0), set = 0, selection = @{kind = GlyphAll(), mask = 0u}},
        at,
        w,
        @{back = 0, input = count, look = 0},
        remaining
    )
in
    glyph_context_arena_capture_t(arena, w, span, count, remaining)
end

fun capture(
    arena: &GlyphContextArena >> GlyphContextArena,
    w: !GlyphContextWindow,
    m: !GlyphMetadata,
    b: !Buf,
    run: !GlyphRun(1),
    node: int,
    count: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
): GlyphContextChainRead = let
    val+ GlyphRun(phase, meta, s) = run
in
    case+ glyph_storage_node(s, airlock_int(node)) of
    | @{found = false, at = _} => @{
            status = GlyphPassReference(),
            chain = glyph_context_chain_empty()
        }
    | @{found = true, at = at} => captured(arena, w, m, b, s, meta, at, count, remaining)
end

fun rebase(
    arena: &GlyphContextArena >> GlyphContextArena,
    chain: GlyphContextChain,
    run: !GlyphRun(1),
    insertion: GlyphContextInsertion,
    remaining: &WorkLeft >> WorkLeft
): GlyphContextChainRead = let
    val+ GlyphRun(phase, meta, s) = run
in
    glyph_context_arena_rebase(arena, chain, s, meta, insertion, remaining)
end

fun sequence(
    arena: !GlyphContextArena,
    r: GlyphContextChainRead,
    ids: string,
    remaining: &WorkLeft >> WorkLeft
): Nat = let
    val expected = ot_fixture_words(ids)

    fun check{n:nat} .<n>. (
        left: int(n),
        arena: !GlyphContextArena,
        chain: GlyphContextChain,
        expected: !Buf,
        index: Nat,
        remaining: &WorkLeft >> WorkLeft,
        acc: Nat
    ): Nat =
        if left = 0 then
            acc
        else let
            val node = glyph_context_arena_node_t(arena, chain, index, remaining)
            val error = test_miss(reverse_pass_ready(node.status)
                andalso ieq(node.node, ot_fixture_read16(expected, index * 2)))
        in
            check(left - 1, arena, chain, expected, (index + 1), remaining, (acc + error))
        end

    val count = ((buf_len(expected) - 8) / 2)
    val check_n = airlock_int(count)
    val errors = (
        if check_n >= 0 then
            check(check_n, arena, r.chain, expected, 0, remaining, 0)
        else
            1
    ): Nat
    val status = reverse_pass_ready(r.status) andalso ieq(r.chain.count, count)
    val () = buf_free(expected)
in
    (errors + test_miss(status))
end

fun expanded(
    arena: &GlyphContextArena >> GlyphContextArena,
    a: GlyphContextChainRead,
    c: GlyphContextChainRead,
    source: !GlyphRun(1),
    remaining: &WorkLeft >> WorkLeft,
    errors: &Nat >> _
): GlyphRun(1) = let
    val clone = glyph_run_clone(source)
    val reserved = run_test_take(glyph_run_reserve(clone, 6), run_test_updated, errors)
    val output = bufn_make(12)
    val () = bufn_set32(output, 0, 20)
    and () = bufn_set32(output, 1, 21)
    and () = bufn_set32(output, 2, 22)
    val run = run_test_take(glyph_run_multiple(reserved, 1, output, 3), run_test_updated, errors)
    val () = bufn_free(output)
    val insertion: GlyphContextInsertion = @{node = 1, first = 4, added = 2}
    val parent = rebase(arena, a.chain, run, insertion, remaining)
    val child = rebase(arena, c.chain, run, insertion, remaining)
    val () =
        errors :=
            errors
                + sequence(arena, parent, "0000 0001 0004 0005 0002 0003", remaining)
                + sequence(arena, child, "0001 0004 0005 0002 0003", remaining)
    val ids = run_test_nodes(0, 1)
    val run = run_test_take(glyph_run_ligate(run, ids, 2, 14), run_test_updated, errors)
    val () = bufn_free(ids)
    val parent = rebase(arena, parent.chain, run, @{node = ~1, first = 0, added = 0}, remaining)
    val child = rebase(arena, child.chain, run, @{node = ~1, first = 0, added = 0}, remaining)
    val () =
        errors :=
            errors
                + sequence(arena, parent, "0000 0004 0005 0002 0003", remaining)
                + sequence(arena, child, "0004 0005 0002 0003", remaining)
in
    run
end

implement context_arena_edits() = let
    var errors: Nat = 0
    and remaining: WorkLeft = 4096
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val run = ligation_test_run("0005 0006 0007 0008", errors)
    val w = window_test_make(@{back = 0, input = 4, look = 0})
    var arena: GlyphContextArena = glyph_context_arena_make(128)
    val a = capture(arena, w, m, b, run, 0, 4, remaining)
    val c = capture(arena, w, m, b, run, 1, 3, remaining)
    val result = expanded(arena, a, c, run, remaining, errors)
    val source = glyph_run_query(run, 1)
    and meta = glyph_run_meta(run)
    and target = glyph_run_meta(result)
    val () =
        if ieq(source.core.glyph, 6)
            andalso ieq(meta.used, 4)
            andalso ieq(meta.live, 4)
            andalso ieq(target.used, 6)
            andalso ieq(target.live, 5)
        then
            ()
        else
            errors := (errors + (1))
    val () = glyph_run_dispose(result)
    and () = glyph_run_dispose(run)
    and () = glyph_window_dispose(w)
    val () = glyph_context_arena_dispose(arena)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
