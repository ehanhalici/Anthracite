#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/context/ot_context_contracts.sats"
#include "font/opentype/context/ot_context_holder.hats"

fun ot_context_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
): OtContextRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_context_parse(b, span, glyphs, lookups, domain, mode)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_context_match_t{kind:int}{c:nat}(
    b: !Buf,
    program: !OtContextProgram(kind),
    input: !BufN(c),
    count: int,
    start: int
): OtContextMatch(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_context_match_n(b, program, input, count, start)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_context_match_bounded_t{kind:int}{c:nat}(
    b: !Buf,
    program: !OtContextProgram(kind),
    input: !BufN(c),
    count: int,
    start: int,
    inputLimit: int
): OtContextMatch(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_context_match_bounded_n(b, program, input, count, start, inputLimit)
    val () = buf_unindex_borrow(b)
in
    r
end

fun input(): [n:nat] BufN(n) = let
    val b = bufn_make(24)
    val () = bufn_set32(b, 0, 1)
    and () = bufn_set32(b, 1, 2)
    and () = bufn_set32(b, 2, 5)
    val () = bufn_set32(b, 3, 6)
    and () = bufn_set32(b, 4, 7)
    and () = bufn_set32(b, 5, 8)
in
    b
end

fun poke{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 16 then
        bufn_set32(b, 3, 9)
    else
        ()

fun action_is{kind:int}(a: OtContextActionRead(kind), position: int, lookup: int): bool =
    case+ a of
    | ~ContextActionFound(x) => ieq(x.position, position) andalso ieq(x.lookup, lookup)
    | ~ContextActionOutside() => false

fun actions{kind:int}(b: !Buf, r: OtContextMatch(kind)): Nat = let
    val w = r
in
    if not(w.matched) orelse ine(w.inputCount, 2) then
        1
    else if w.actionCount = 2 then let
        val first = ot_context_action(b, w, 0)
        val second = ot_context_action(b, w, 1)
        val a = action_is(first, 1, 2)
        and b = action_is(second, 0, 1)
    in
        if a andalso b then 0 else 1
    end else
        1
end

fun bounded{kind:int}{n:nat}(
    b: !Buf,
    p: !OtContextProgram(kind),
    v: !BufN(n),
    which: ContextFixture
): Nat = let
    val short = ot_context_match_bounded_t(b, p, v, 6, 2, 1)
    val exact = ot_context_match_bounded_t(b, p, v, 6, 2, 2)
    val negative = ot_context_match_bounded_t(b, p, v, 6, 2, ~1)
    val beyond = ot_context_match_bounded_t(b, p, v, 6, 2, 5)
    val limits = ot_context_limits(b, p)
    val context: int =
        case+ context_fixture_mode(which) of
        | ContextPlain() => 0
        | ContextChained() => 2
    val valid =
        not(short.matched)
            andalso not(negative.matched)
            andalso not(beyond.matched)
            andalso ieq(limits.input, 2)
            andalso ieq(limits.back, context)
            andalso ieq(limits.look, context)
in
    (actions(b, exact) + test_miss(valid))
end

fun queried{kind:int}(b: !Buf, p: !OtContextProgram(kind), which: ContextFixture): Nat = let
    val v = input()
    val bounded_errors = bounded(b, p, v, which)
    val r = ot_context_match_t(b, p, v, 6, 2)
    val boundary = ot_context_match_t(b, p, v, 7, 2)
    val before = ot_context_match_t(b, p, v, 6, ~1)
    val miss = ot_context_match_t(b, p, v, 6, 0)
    val () = poke(v)
    val changed = ot_context_match_t(b, p, v, 6, 2)
    val expected = context_fixture_classes(which)
    val () = bufn_free(v)
in
    (bounded_errors
        + (actions(b, r)
            + test_miss(not(boundary.matched)
                andalso not(before.matched)
                andalso not(miss.matched)
                andalso (changed.matched = expected))))
end

fun parsed{kind:int}(b: !Buf, which: ContextFixture, domain: OtLayoutDomain(kind)): Nat =
    case+ ot_context_parse_t(b, ot_fixture_span(b), 10, 3, domain, context_fixture_mode(which)) of
    | ~ContextRejected(e) => 1
    | ~ContextAccepted(p) => let
            val errors: Nat = queried(b, p, which)
            val () = ot_context_dispose(p)
        in
            errors
        end

fun check(which: ContextFixture): Nat = let
    val b = context_fixture(which)
    val errors: Nat = parsed(b, which, OtSubstitution()) + parsed(b, which, OtPositioning())
    val () = buf_free(b)
in
    errors
end

implement context_test_match() =
    check(PlainGlyph())
        + check(PlainClass())
        + check(PlainCoverage())
        + check(ChainGlyph())
        + check(ChainClass())
        + check(ChainCoverage())
