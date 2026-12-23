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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_single_contracts.sats"
#include "font/opentype/substitution/gsub_single_holder.hats"
#include "./../../../support/test_fill.hats"

fun gsub_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubSingleRead = let
    val () = buf_index_borrow(b)
    val r = gsub_single_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun array_fixture(): Buf = let
    val b = buf_make(131074)
    val () = fixture_put16(b, 8, 2)
    and () = fixture_put16(b, 10, 65534)
    val () = fixture_put16(b, 12, 32764)
    val () = fixture_put16(b, 65542, 1)
    and () = fixture_put16(b, 65544, 32764)
    val () = test_fill(b)
in
    b
end

fun rows{n:nat} .<n>. (n: int(n), b: !Buf, i: int): void =
    if n = 0 then
        ()
    else let
        val () = fixture_put16(b, (14 + (i * 2)), 32763 - i)
        val () = fixture_put16(b, (65546 + (i * 2)), i)
    in
        rows(n - 1, b, (i + 1))
    end

datatype QueryOracle =
      IdentityRange
    | ReverseArray

fun oracle(glyph: int, kind: QueryOracle): GsubSingleResult = let
    val g = airlock_int(glyph)
in
    case+ kind of
    | IdentityRange() =>
        if g < 0 then
            @{matched = false, glyph = g}
        else if g < WORD16_MAX_VALUE then
            @{matched = true, glyph = g}
        else
            @{matched = false, glyph = g}
    | ReverseArray() =>
        if g < 0 then
            @{matched = false, glyph = g}
        else if g < 32764 then
            @{matched = true, glyph = 32763 - g}
        else
            @{matched = false, glyph = g}
end

fun queries{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    t: !GsubSingle,
    kind: QueryOracle,
    glyph: int,
    total: Nat
): Nat =
    if n = 0 then
        total
    else let
        val expected = oracle(glyph, kind)
        val result = gsub_single_query(b, t, glyph)
        val ok = (expected.matched = result.matched) andalso ieq(expected.glyph, result.glyph)
    in
        queries(n - 1, b, t, kind, (glyph + 1), (total + test_miss(ok)))
    end

fun parsed(b: !Buf, glyphs: int, kind: QueryOracle): Nat =
    case+ gsub_single_parse_t(b, ot_fixture_span(b), glyphs) of
    | ~SingleRejected(e) => 1
    | ~SingleAccepted(t) => let
            val errors: Nat = queries(65538, b, t, kind, ~1, 0)
            val () = gsub_single_dispose(t)
        in
            errors
        end

fun deltas{n:nat} .<n>. (n: int(n), b: !Buf, raw: int, total: Nat): Nat =
    if n = 0 then
        total
    else let
        val () = ot_fixture_put16(b, 4, raw)
        val error = (
            if ieq(raw, WORD16_MAX_VALUE) then
                single_reject(b, ot_fixture_span(b), WORD16_MAX_VALUE)
            else
                single_expect(b, ot_fixture_span(b), WORD16_MAX_VALUE, 0, raw)
        ): Nat
    in
        deltas(n - 1, b, (raw + 1), (total + error))
    end

implement single_test_stress() = let
    val b = array_fixture()
    val () = rows(32764, b, 0)
    val a = parsed(b, 32764, ReverseArray())
    val () = buf_free(b)
    val r = ot_fixture_words("0001 0006 0000 0002 0001 0000 FFFE 0000")
    val c = parsed(r, WORD16_MAX_VALUE, IdentityRange())
    val () = buf_free(r)
    val d = ot_fixture_words("0001 0006 0000 0001 0001 0000")
    val e = deltas(WORD16_MODULUS, d, 0, 0)
    val () = buf_free(d)
in
    a + c + e
end
