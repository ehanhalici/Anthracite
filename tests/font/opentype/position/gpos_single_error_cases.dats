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
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_value_contracts.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
staload "font/opentype/position/gpos_single_contracts.sats"

fun gpos_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): GposSingleRead = let
    val () = buf_index_borrow(b)
    val r = gpos_single_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun reject(b: !Buf, s: OtSpan, glyphs: int): Nat =
    case+ gpos_single_parse_t(b, s, glyphs) of
    | ~PositionSingleRejected(e) => 0
    | ~PositionSingleAccepted(t) => let
            val () = gpos_single_dispose(t)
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

fun fixture(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat = truncations(b)
    val () = buf_free(b)
in
    errors
end

fun malformed(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat = reject(b, ot_fixture_span(b), 10)
    val () = buf_free(b)
in
    errors
end

fun domains(): Nat = let
    val b = ot_fixture_words("0001 0006 0000 0001 0001 0005")
    val errors: Nat =
        reject(b, ot_fixture_span(b), 0)
            + reject(b, ot_fixture_span(b), WORD16_MODULUS)
            + reject(b, @{offset = ~1, length = 12}, 10)
            + reject(b, @{offset = 8, length = SIGNED_INT_MAX_VALUE}, 10)
    val () = buf_free(b)
in
    errors
end

implement gpos_single_test_errors() =
    domains()
        + fixture("0001 000A 0005 FFFF 0002 0001 0002 0005 0006")
        + fixture("0002 0010 0005 0002 FFFF 0002 0003 FFFC 0001 0002 0005 0006")
        + malformed("0003 0006 0000 0001 0001 0005")
        + malformed("0001 0006 0100 0001 0001 0005")
        + malformed("0001 0000 0000 0001 0001 0005")
        + malformed("0001 0004 0000 0001 0001 0005")
        + malformed("0002 0008 0000 0001 0001 0002 0005 0006")
        + malformed("0001 0008 0010 0006 0001 0001 0005")
        + malformed(
            "0002 0010 0010 0002 0016 0006 0000 0000 0001 0002 0005 0006 0005 0006 0001 B000"
        )
