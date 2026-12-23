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
    val b = bufn_make(16)
    val () = bufn_set32(b, 0, 5)
    and () = bufn_set32(b, 1, 6)
    and () = bufn_set32(b, 2, 7)
in
    b
end

fun noop(b: !Buf, mode: OtContextMode): Nat =
    case+ ot_context_parse_t(b, ot_fixture_span(b), 10, 3, OtSubstitution(), mode) of
    | ~ContextRejected(e) => 1
    | ~ContextAccepted(program) => let
            val v = input()
            val r = ot_context_match_t(b, program, v, 3, 0)
            val ok =
                ot_context_matched(r.outcome)
                    andalso ieq(r.inputCount, 2)
                    andalso ieq(r.actionCount, 0)
            val () = bufn_free(v)
            and () = ot_context_dispose(program)
        in
            if ok then 0 else 1
        end

fun empty_set(): Nat = let
    val b = context_fixture(PlainGlyph())
    val () = ot_fixture_put16(b, 6, 0)
    val errors: Nat =
        case+ ot_context_parse_t(b, ot_fixture_span(b), 10, 3, OtSubstitution(), ContextPlain()) of
        | ~ContextRejected(e) => 1
        | ~ContextAccepted(program) => let
                val v = input()
                val r = ot_context_match_t(b, program, v, 3, 0)
                val () = bufn_free(v)
                and () = ot_context_dispose(program)
            in
                if ot_context_matched(r.outcome) then 1 else 0
            end
    val () = buf_free(b)
in
    errors
end

fun ignored_extra(): Nat = let
    val b = ot_fixture_words("0001 0008 0001 0010 0001 0002 0005 0006 0001 0004 0002 0000 0006")
    val errors: Nat =
        case+ ot_context_parse_t(b, ot_fixture_span(b), 10, 0, OtSubstitution(), ContextPlain()) of
        | ~ContextRejected(e) => 1
        | ~ContextAccepted(program) => let
                val v = input()
                val r = ot_context_match_t(b, program, v, 3, 1)
                val () = bufn_free(v)
                and () = ot_context_dispose(program)
            in
                if ot_context_matched(r.outcome) then 1 else 0
            end
    val () = buf_free(b)
in
    errors
end

fun lookup_is{kind:int}(a: OtContextActionRead(kind), lookup: int): bool =
    case+ a of
    | ~ContextActionFound(x) => ieq(x.lookup, lookup)
    | ~ContextActionOutside() => false

fun priority(b: !Buf, expected: int, lookup: int): Nat =
    case+ ot_context_parse_t(b, ot_fixture_span(b), 10, 3, OtSubstitution(), ContextPlain()) of
    | ~ContextRejected(e) => 1
    | ~ContextAccepted(program) => let
            val v = input()
            val r = ot_context_match_t(b, program, v, 3, 0)
            val w = r
            val error: int =
                if not(ot_context_matched(w.outcome)) orelse ine(w.inputCount, expected) then
                    1
                else if w.actionCount = 1 then let
                    val action = ot_context_action(b, w, 0)
                    val hit = lookup_is(action, lookup)
                in
                    if hit then 0 else 1
                end else
                    1
            val () = bufn_free(v)
            and () = ot_context_dispose(program)
        in
            error
        end

fun limited_priority(): Nat = let
    val b = ot_fixture_words(
        "0001 0008 0001 000E 0001 0001 0005 0002 0006 0010 0002 0001 0006 0000 0001 0001 0001 0000 0002"
    )
    val errors: Nat =
        case+ ot_context_parse_t(b, ot_fixture_span(b), 10, 3, OtSubstitution(), ContextPlain()) of
        | ~ContextRejected(e) => 1
        | ~ContextAccepted(p) => let
                val v = input()
                val r = ot_context_match_bounded_t(b, p, v, 3, 0, 1)
                val limits = ot_context_limits(b, p)
                val w = r
                val ok: bool =
                    if w.actionCount = 1 then let
                        val action = ot_context_action(b, w, 0)
                        val hit = lookup_is(action, 2)
                    in
                        ot_context_matched(w.outcome)
                            andalso ieq(w.inputCount, 1)
                            andalso hit
                            andalso ieq(limits.input, 2)
                    end else
                        false
                val () = bufn_free(v)
                and () = ot_context_dispose(p)
            in
                if ok then 0 else 1
            end
    val () = buf_free(b)
in
    errors
end

implement context_test_priority() = let
    val n = context_fixture(PlainCoverage())
    val () = ot_fixture_put16(n, 4, 0)
    val no_actions = noop(n, ContextPlain())
    val () = buf_free(n)
    val b = ot_fixture_words(
        "0001 0008 0001 000E 0001 0001 0005 0002 0006 0010 0002 0001 0006 0000 0001 0003 0001 0006 0007 0001 0002"
    )
    val first = priority(b, 2, 1)
    val () = ot_fixture_put16(b, 16, 16)
    and () = ot_fixture_put16(b, 18, 6)
    val second = priority(b, 3, 2)
    val () = buf_free(b)
in
    no_actions + first + second + empty_set() + ignored_extra() + limited_priority()
end
