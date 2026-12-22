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
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_ligature_contracts.sats"
#include "font/opentype/substitution/gsub_ligatures_holder.hats"

fun gsub_ligatures_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubLigaturesRead = let
    val () = buf_index_borrow(b)
    val r = gsub_ligatures_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ligature_fixture() =
    ot_fixture_words(
        "0001 0008 0001 000E 0001 0001 0001 0003 0008 000E 0016 0009 0002 0002 0008 0003 0002 0003 0007 0001"
    )

fun input(): [n:nat] BufN(n) = let
    val b = bufn_make(16)
    val () = bufn_set32(b, 0, 99)
    and () = bufn_set32(b, 1, 1)
    val () = bufn_set32(b, 2, 2)
    and () = bufn_set32(b, 3, 3)
in
    b
end

fun poke{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 12 then
        bufn_set32(b, 2, 4)
    else
        ()

fun expect{n:nat}(
    b: !Buf,
    t: !GsubLigatures,
    v: !BufN(n),
    count: int,
    start: int,
    glyph: int,
    components: int
): Nat = let
    val r = gsub_ligatures_match(b, t, v, count, start)
    val expected = igt(components, 0)
in
    if (r.matched = expected) andalso ieq(r.glyph, glyph) andalso ieq(r.components, components) then
        0
    else
        1
end

fun queries(b: !Buf, longest: int): Nat =
    case+ gsub_ligatures_parse_t(b, ot_fixture_span(b), 10) of
    | ~LigaturesRejected(e) => 1
    | ~LigaturesAccepted(t) => let
            val v = input()
            val errors: Nat =
                expect(b, t, v, 4, 1, longest, if ieq(longest, 9) then 2 else 3)
                    + expect(b, t, v, 3, 1, 9, 2)
                    + expect(b, t, v, 2, 1, 7, 1)
                    + expect(b, t, v, 4, 0, 0, 0)
                    + expect(b, t, v, 4, ~1, 0, 0)
                    + expect(b, t, v, 4, 4, 0, 0)
                    + expect(b, t, v, 5, 1, 0, 0)
            val () = poke(v)
            val mismatch = expect(b, t, v, 4, 1, 7, 1)
            val () = bufn_free(v)
            and () = gsub_ligatures_dispose(t)
        in
            errors + mismatch
        end

fun empty(): Nat = let
    val b = ot_fixture_words("0001 0008 0001 000E 0001 0001 0000 0000")
    val errors = (
        case+ gsub_ligatures_parse_t(b, ot_fixture_span(b), 1) of
        | ~LigaturesRejected(e) => 1
        | ~LigaturesAccepted(t) => let
                val v = bufn_make(4)
                val errors: Nat = expect(b, t, v, 1, 0, 0, 0)
                val () = bufn_free(v)
                and () = gsub_ligatures_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

implement ligature_test_priority() = let
    val b = ligature_fixture()
    val first = queries(b, 9)
    val () = ot_fixture_put16(b, 16, 14)
    and () = ot_fixture_put16(b, 18, 8)
    val second = queries(b, 8)
    val () = buf_free(b)
in
    first + second + empty()
end
