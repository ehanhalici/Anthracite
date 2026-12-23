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

fun poke{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 262140 then
        bufn_set32(b, 65534, 1)
    else
        ()

fun parsed(b: !Buf): Nat =
    case+ ot_context_parse_t(b, ot_fixture_span(b), 2, 0, OtSubstitution(), ContextPlain()) of
    | ~ContextRejected(e) => 1
    | ~ContextAccepted(program) => let
            val v = bufn_make(262140)
            val r = ot_context_match_t(b, program, v, WORD16_MAX_VALUE, 0)
            val short = ot_context_match_t(b, program, v, 65534, 0)
            val () = poke(v)
            val bad = ot_context_match_t(b, program, v, WORD16_MAX_VALUE, 0)
            val ok =
                ot_context_matched(r.outcome)
                    andalso ieq(r.inputCount, WORD16_MAX_VALUE)
                    andalso ieq(r.actionCount, 0)
                    andalso not(ot_context_matched(short.outcome))
                    andalso not(ot_context_matched(bad.outcome))
            val () = bufn_free(v)
            and () = ot_context_dispose(program)
        in
            if ok then 0 else 1
        end

implement context_test_stress() = let
    var b = ot_fixture_words("0001 0008 0001 000E 0001 0001 0000 0001 0004 FFFF 0000")
    val () = buf_extend(b, 131098)
    val errors: Nat = parsed(b)
    val () = buf_free(b)
in
    errors
end
