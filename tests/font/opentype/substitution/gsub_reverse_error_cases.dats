#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/substitution/gsub_reverse.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_reverse_contracts.sats"
#include "font/opentype/substitution/gsub_reverse_holder.hats"

fun gsub_reverse_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubReverseRead = let
    val () = buf_index_borrow(b)
    val r = gsub_reverse_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun reject(b: !Buf, s: OtSpan, glyphs: int): Nat =
    case+ gsub_reverse_parse_t(b, s, glyphs) of
    | ~ReverseRejected(e) => 0
    | ~ReverseAccepted(t) => let
            val () = gsub_reverse_dispose(t)
        in
            1
        end

fun cuts{n:nat} .<n>. (n: int(n), b: !Buf, length: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else
        cuts(n - 1, b, (length + 1), (acc + reject(b, @{offset = 8, length = length}, 10)))

(* The window length comes from the fixture size: a negative one is a counted failure, not zero. *)
fun cuts_of(x: int, b: !Buf): Nat =
    case+ nat_ix(x) of
    | ~Some_vt(n) => cuts(n, b, 0, 0)
    | ~None_vt() => 1

fun changed(at: int, value: int): Nat = let
    val b = reverse_fixture()
    val () = ot_fixture_put16(b, at, value)
    val errors: Nat = reject(b, ot_fixture_span(b), 10)
    val () = buf_free(b)
in
    errors
end

implement reverse_test_errors() = let
    val b = reverse_fixture()
    val errors: Nat =
        cuts_of(isub(buf_len(b), 8), b)
            + reject(b, ot_fixture_span(b), 0)
            + reject(b, ot_fixture_span(b), WORD16_MODULUS)
            + reject(b, @{offset = ~1, length = 48}, 10)
            + reject(b, @{offset = 8, length = SIGNED_INT_MAX_VALUE}, 10)
    val () = buf_free(b)
in
    errors
        + changed(0, 2)
        + changed(2, 0)
        + changed(2, 19)
        + changed(4, WORD16_MAX_VALUE)
        + changed(6, 0)
        + changed(10, WORD16_MAX_VALUE)
        + changed(12, WORD16_MAX_VALUE)
        + changed(14, 1)
        + changed(16, 10)
        + changed(22, 3)
        + changed(26, 5)
end
