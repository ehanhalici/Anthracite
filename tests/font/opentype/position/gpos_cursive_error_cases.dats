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

fun gpos_cursive_parse_t(b: !Buf, span: OtSpan, glyphs: int): GposCursiveRead = let
    val () = buf_index_borrow(b)
    val r = gpos_cursive_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun reject(b: !Buf, s: OtSpan, glyphs: int): Nat =
    case+ gpos_cursive_parse_t(b, s, glyphs) of
    | ~CursiveRejected(e) => 0
    | ~CursiveAccepted(t) => let
            val () = gpos_cursive_dispose(t)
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

fun change(at: int, value: int): Nat = let
    val b = gpos_cursive_fixture()
    val () = ot_fixture_put16(b, at, value)
    val errors: Nat = reject(b, ot_fixture_span(b), 10)
    val () = buf_free(b)
in
    errors
end

fun domains(): Nat = let
    val b = gpos_cursive_fixture()
    val errors: Nat =
        reject(b, ot_fixture_span(b), 0)
            + reject(b, ot_fixture_span(b), WORD16_MODULUS)
            + reject(b, @{offset = ~1, length = 36}, 10)
            + reject(b, @{offset = 8, length = SIGNED_INT_MAX_VALUE}, 10)
            + truncations(b)
    val () = buf_free(b)
in
    errors
end

fun presence(): Nat = let
    val b = ot_fixture_words("0000")
    val s = ot_fixture_span(b)
    val required = (
        case+ ot_anchor_slot_parse(b, s, 0, 2, AnchorRequired()) of
        | ~AnchorSlotRejected(e) => 0
        | ~AnchorSlotAccepted(v) => 1
    ): Nat
    val optional = (
        case+ ot_anchor_slot_parse(b, s, 0, 2, AnchorOptional()) of
        | ~AnchorSlotRejected(e) => 1
        | ~AnchorSlotAccepted(v) => (
                case+ v.kind of
                | AnchorMissing() => 0
                | AnchorPresent() => 1
            )
    ): Nat
    val () = buf_free(b)
in
    (required + optional)
end

implement gpos_cursive_test_errors() =
    domains()
        + presence()
        + change(0, 2)
        + change(2, 0)
        + change(2, 12)
        + change(4, 1)
        + change(6, 4)
        + change(8, WORD16_MAX_VALUE)
        + change(10, 4)
        + change(22, 4)
        + change(28, 4)
        + change(14, 3)
