#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
#include "font/glyph/pass/glyph_pass_single_holder.hats"

fun gsub_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubSingleRead = let
    val () = buf_index_borrow(b)
    val r = gsub_single_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_pass_single_t(
    b: !Buf,
    table: !GsubSingle,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_single(b, table, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun inspect{n:nat} .<n>. (n: int(n), run: !GlyphRun(1), i: GlyphLinkId, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val v = glyph_run_query(run, i)
        val ok =
            ieq(v.core.glyph, (11 + (i % 16)))
                andalso ieq(v.core.sourceStart, i * 2)
                andalso ieq(v.core.sourceEnd, (i + 1) * 2)
                andalso ieq(v.core.cluster, i)
    in
        inspect(n - 1, run, (i + 1), (acc + test_miss(ok)))
    end

implement pass_test_stress() = let
    val b = ot_fixture_words("0001 0006 0001 0002 0001 000A 0019 0000")
    val errors = (
        case+ gsub_single_parse_t(b, ot_fixture_span(b), 128) of
        | ~SingleRejected(e) => 1
        | ~SingleAccepted(t) => let
                var e: int = 0
                val run = pass_test_take(
                    glyph_pass_single_t(
                        b,
                        t,
                        pass_test_run(WORD16_SIGN_BIT),
                        @{kind = GlyphAll(), mask = 0u}
                    ),
                    WORD16_SIGN_BIT,
                    WORD16_SIGN_BIT,
                    e
                )
                val extra = inspect(WORD16_SIGN_BIT, run, 0, 0)
                val () = glyph_run_dispose(run)
                and () = gsub_single_dispose(t)
            in
                e + extra
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end
