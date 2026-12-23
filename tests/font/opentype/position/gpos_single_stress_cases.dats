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
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_value_contracts.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
staload "font/opentype/position/gpos_single_contracts.sats"
#include "font/opentype/position/gpos_test_single.hats"
#include "./../../../support/test_fill.hats"

fun gpos_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestSingleRead =
    test_single_parse(b, span, glyphs)

fun rows{n:nat} .<n>. (n: int(n), b: !Buf, i: int): void =
    if n = 0 then
        ()
    else let
        val () = ot_fixture_put16(b, (8 + (i * 2)), i % WORD16_MODULUS)
    in
        rows(n - 1, b, (i + 1))
    end

fun queries{n:nat} .<n>. (n: int(n), b: !Buf, t: !TestSingle, i: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val r = test_single_query(b, t, i)
        val expected =
            if ilt(i, WORD16_SIGN_BIT) then
                i
            else
                (i - WORD16_MODULUS)
    in
        queries(
            n - 1,
            b,
            t,
            (i + 1),
            (acc + test_miss(r.matched andalso ieq(r.value.units.xPlace, expected)))
        )
    end

fun fixture(): Buf = let
    val b = buf_make(65552)
    val () = test_fill(b)
    val () = ot_fixture_put16(b, 0, 2)
    and () = ot_fixture_put16(b, 2, 6)
    val () = ot_fixture_put16(b, 4, 1)
    and () = rows(32763, b, 0)
    val () = ot_fixture_put16(b, 2, 65534)
    and () = ot_fixture_put16(b, 6, 32763)
    val () = ot_fixture_put16(b, 65534, 2)
    and () = ot_fixture_put16(b, WORD16_MODULUS, 1)
    val () = ot_fixture_put16(b, 65538, 0)
    and () = ot_fixture_put16(b, 65540, 32762)
    val () = ot_fixture_put16(b, 65542, 0)
in
    b
end

fun indexed(): Nat = let
    val b = fixture()
    val errors = (
        case+ gpos_single_parse_t(b, ot_fixture_span(b), 32763) of
        | ~TestSingleRejected(e) => 1
        | ~TestSingleAccepted(t) => let
                val errors: Nat = queries(32763, b, t, 0, 0)
                val () = test_single_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

fun zero_queries{n:nat} .<n>. (n: int(n), b: !Buf, t: !TestSingle, i: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val r = test_single_query(b, t, i)
    in
        zero_queries(
            n - 1,
            b,
            t,
            (i + 1),
            (acc + test_miss(r.matched andalso ieq(r.value.units.xPlace, 0)))
        )
    end

fun empty_values(): Nat = let
    val b = ot_fixture_words("0002 0008 0000 FFFF 0002 0001 0000 FFFE 0000")
    val errors = (
        case+ gpos_single_parse_t(b, ot_fixture_span(b), WORD16_MAX_VALUE) of
        | ~TestSingleRejected(e) => 1
        | ~TestSingleAccepted(t) => let
                val errors: Nat = zero_queries(WORD16_MAX_VALUE, b, t, 0, 0)
                val () = test_single_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

implement gpos_single_test_stress() = indexed() + empty_values()
