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
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_pair_contracts.sats"

fun gpos_pair_parse_t(b: !Buf, span: OtSpan, glyphs: int): GposPairRead = let
    val () = buf_index_borrow(b)
    val r = gpos_pair_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun rows{n:nat} .<n>. (n: int(n), b: !Buf, i: int): void =
    if n = 0 then
        ()
    else let
        val () = ot_fixture_put16(b, (20 + imul(i, 2)), i)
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

fun queries{n:nat} .<n>. (n: int(n), b: !Buf, t: !GposPairs, i: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val r = gpos_pair_query(b, t, 0, i)
        val ok =
            r.matched andalso ieq(r.first.units.xAdvance, 0) andalso ieq(r.second.units.xAdvance, 0)
    in
        queries(n - 1, b, t, (i + 1), (acc + test_miss(ok)))
    end

implement gpos_pair_test_stress() = let
    val b = fixture()
    val errors = (
        case+ gpos_pair_parse_t(b, ot_fixture_span(b), WORD16_MAX_VALUE) of
        | ~PairRejected(e) => 1
        | ~PairAccepted(t) => let
                val errors: Nat = queries(WORD16_MAX_VALUE, b, t, 0, 0)
                val () = gpos_pair_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end
