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
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_mark_matrix_contracts.sats"

fun gpos_mark_matrix_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixRead(kind) = let
    val () = buf_index_borrow(b)
    val r = gpos_mark_matrix_parse(b, span, glyphs, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

fun reject(b: !Buf, s: OtSpan, glyphs: int): Nat =
    case+ gpos_mark_matrix_parse_t(b, s, glyphs, MarkToBase()) of
    | ~MarkMatrixRejected(e) => 0
    | ~MarkMatrixAccepted(t) => let
            val () = gpos_mark_matrix_dispose(t)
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
    val b = mark_matrix_fixture()
    val () = ot_fixture_put16(b, at, value)
    val errors: Nat = reject(b, ot_fixture_span(b), 10)
    val () =
        if igt(errors, 0) then
            println!(
                "event=mark_matrix_mutation field=",
                at,
                " value=",
                value,
                " expected_rejected=false"
            )
        else
            ()
    val () = buf_free(b)
in
    errors
end

fun domains(): Nat = let
    val b = mark_matrix_fixture()
    val errors: Nat =
        reject(b, ot_fixture_span(b), 0)
            + reject(b, ot_fixture_span(b), WORD16_MODULUS)
            + reject(b, @{offset = ~1, length = 78}, 10)
            + reject(b, @{offset = 8, length = SIGNED_INT_MAX_VALUE}, 10)
            + truncations(b)
    val () = buf_free(b)
in
    errors
end

implement mark_matrix_test_errors() =
    domains()
        + change(0, 2)
        + change(2, 0)
        + change(4, 10)
        + change(6, 0)
        + change(8, 0)
        + change(10, 0)
        + change(28, 1)
        + change(30, 2)
        + change(32, 0)
        + change(36, 0)
        + change(50, 1)
        + change(52, 8)
        + change(34, 2)
        + change(60, 4)
