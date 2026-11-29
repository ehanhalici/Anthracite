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

fun reject(b: !Buf, s: OtSpan, glyphs: int): Nat =
    case+ gpos_pair_parse_t(b, s, glyphs) of
    | ~PairRejected(e) => 0
    | ~PairAccepted(t) => let
            val () = gpos_pair_dispose(t)
        in
            1
        end

fun cuts{n:nat} .<n>. (n: int(n), b: !Buf, len: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else
        cuts(n - 1, b, (len + 1), (acc + reject(b, @{offset = 8, length = len}, 10)))

(* A fixture shorter than its 8-byte header is itself a test fault: counted as one error, never clamped. *)
fun truncations(b: !Buf): Nat = let
    val n = airlock_int(isub(buf_len(b), 8))
in
    if n >= 0 then cuts(n, b, 0, 0) else 1
end

fun truncated(which: PairFixture): Nat = let
    val b = gpos_pair_fixture(which)
    val errors: Nat = truncations(b)
    val () = buf_free(b)
in
    errors
end

fun change(which: PairFixture, at: int, value: int): Nat = let
    val b = gpos_pair_fixture(which)
    val () = ot_fixture_put16(b, at, value)
    val errors: Nat = reject(b, ot_fixture_span(b), 10)
    val () = buf_free(b)
in
    errors
end

fun domains(): Nat = let
    val b = gpos_pair_fixture(GlyphPairs())
    val errors: Nat =
        reject(b, ot_fixture_span(b), 0)
            + reject(b, ot_fixture_span(b), WORD16_MODULUS)
            + reject(b, @{offset = ~1, length = 20}, 10)
            + reject(b, @{offset = 8, length = SIGNED_INT_MAX_VALUE}, 10)
    val () = buf_free(b)
in
    errors
end

implement gpos_pair_test_errors() =
    domains()
        + truncated(GlyphPairs())
        + truncated(ClassPairs())
        + truncated(ZeroPairs())
        + truncated(DevicePairs())
        + truncated(AbsentSecond())
        + change(GlyphPairs(), 0, 3)
        + change(GlyphPairs(), 2, 0)
        + change(GlyphPairs(), 4, 256)
        + change(GlyphPairs(), 6, 256)
        + change(GlyphPairs(), 8, 1)
        + change(GlyphPairs(), 10, 0)
        + change(GlyphPairs(), 24, 10)
        + change(GlyphPairs(), 30, 6)
        + change(DevicePairs(), 24, 6)
        + change(ClassPairs(), 8, 0)
        + change(ClassPairs(), 10, 0)
        + change(ClassPairs(), 12, 0)
        + change(ClassPairs(), 14, 0)
        + change(ClassPairs(), 58, 2)
        + change(ClassPairs(), 14, WORD16_MAX_VALUE)
