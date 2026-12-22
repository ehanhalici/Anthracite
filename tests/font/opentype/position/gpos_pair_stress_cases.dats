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
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_pair_contracts.sats"
#include "font/opentype/position/gpos_test_pair.hats"

fun gpos_pair_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestPairRead =
    test_pair_parse(b, span, glyphs)

fun rows{n:nat} .<n>. (n: int(n), b: !Buf, i: int): void =
    if n = 0 then
        ()
    else let
        val () = ot_fixture_put16(b, (20 + (i * 2)), i)
    in
        rows(n - 1, b, (i + 1))
    end

fun fixture(): Buf = let
    var b = ot_fixture_words("0001 000C 0000 0000 0001 0012 0001 0001 0000 FFFF")
    val () = buf_extend(b, 131098)
    val () = rows(WORD16_MAX_VALUE, b, 0)
in
    b
end

fun queries{n:nat} .<n>. (n: int(n), b: !Buf, t: !TestPair, i: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val r = test_pair_query(b, t, 0, i)
        val ok =
            r.matched andalso ieq(r.first.units.xAdvance, 0) andalso ieq(r.second.units.xAdvance, 0)
    in
        queries(n - 1, b, t, (i + 1), (acc + test_miss(ok)))
    end

(* The value rows the work budget holds (OT_VALUE_ROWS_MAX in gpos_value_cache_types.sats) are the
   budget in bytes over the 176-byte row of OtValueInfo, an exact quotient: the limit follows the
   layout. *)
fun row_limit(): Nat =
    if sizeof<OtValueInfo> = i2sz(176)
        andalso g0uint_div_size(i2sz(OT_WORK_BUDGET), sizeof<OtValueInfo>)
            = i2sz(OT_VALUE_ROWS_LIMIT)
    then
        0
    else
        1

implement gpos_pair_test_stress() = let
    val b = fixture()
    val errors = (
        case+ gpos_pair_parse_t(b, ot_fixture_span(b), WORD16_MAX_VALUE) of
        | ~TestPairRejected(e) => 1
        | ~TestPairAccepted(t) => let
                val errors: Nat = queries(WORD16_MAX_VALUE, b, t, 0, 0)
                val () = test_pair_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors + row_limit()
end
