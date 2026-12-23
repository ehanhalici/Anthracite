#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_cursive_contracts.sats"
#include "font/opentype/position/gpos_test_cursive.hats"
#include "support/test_fill.hats"

fun gpos_cursive_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestCursiveRead =
    test_cursive_parse(b, span, glyphs)

fun fixture(): Buf = let
    val b = buf_make(65552)
    val () = test_fill(b)
    val () = ot_fixture_put16(b, 0, 1)
    and () = ot_fixture_put16(b, 2, 65534)
    val () = ot_fixture_put16(b, 4, 16382)
    val () = ot_fixture_put16(b, 65534, 2)
    and () = ot_fixture_put16(b, WORD16_MODULUS, 1)
    val () = ot_fixture_put16(b, 65538, 0)
    and () = ot_fixture_put16(b, 65540, 16381)
in
    b
end

fun queries{n:nat} .<n>. (n: int(n), b: !Buf, t: !TestCursive, i: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val r = test_cursive_query(b, t, i)
        val entry =
            case+ r.entry.kind of
            | AnchorMissing() => true
            | AnchorPresent() => false
        val exit =
            case+ r.exit.kind of
            | AnchorMissing() => true
            | AnchorPresent() => false
    in
        queries(n - 1, b, t, (i + 1), (acc + test_miss(r.matched andalso entry andalso exit)))
    end

implement gpos_cursive_test_stress() = let
    val b = fixture()
    val errors = (
        case+ gpos_cursive_parse_t(b, ot_fixture_span(b), 16382) of
        | ~TestCursiveRejected(e) => 1
        | ~TestCursiveAccepted(t) => let
                val errors: Nat = queries(16382, b, t, 0, 0)
                val () = test_cursive_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end
