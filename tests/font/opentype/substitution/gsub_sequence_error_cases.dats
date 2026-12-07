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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_sequence_contracts.sats"
#include "font/opentype/substitution/gsub_sequences_holder.hats"

fun gsub_sequences_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): GsubSequencesRead(kind) = let
    val () = buf_index_borrow(b)
    val r = gsub_sequences_parse(b, span, glyphs, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

fun reject{kind:int}(b: !Buf, s: OtSpan, glyphs: int, domain: GsubSequenceDomain(kind)): Nat =
    case+ gsub_sequences_parse_t(b, s, glyphs, domain) of
    | ~SequencesRejected(e) => 0
    | ~SequencesAccepted(t) => let
            val () = gsub_sequences_dispose(t)
        in
            1
        end

fun cuts{n:nat} .<n>. (n: int(n), b: !Buf, length: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else
        cuts(
            n - 1,
            b,
            (length + 1),
            (acc
                + reject(b, @{offset = 8, length = length}, 8, GsubMultiple())
                + reject(b, @{offset = 8, length = length}, 8, GsubAlternate()))
        )

(* The window length comes from the fixture size: a negative one is a counted failure, not zero. *)
fun cuts_of(x: int, b: !Buf): Nat =
    case+ nat_ix(x) of
    | ~Some_vt(n) => cuts(n, b, 0, 0)
    | ~None_vt() => 1

fun change(at: int, value: int): Nat = let
    val b = sequence_fixture()
    val () = ot_fixture_put16(b, at, value)
    val errors: Nat = reject(b, ot_fixture_span(b), 8, GsubMultiple())
    val () = buf_free(b)
in
    errors
end

fun empty_multiple(): Nat = let
    val b = ot_fixture_words("0001 0008 0001 000E 0001 0001 0000 0000")
    val errors: Nat = reject(b, ot_fixture_span(b), 1, GsubMultiple())
    val () = buf_free(b)
in
    errors
end

implement sequence_test_errors() = let
    val b = sequence_fixture()
    val errors: Nat =
        cuts_of(isub(buf_len(b), 8), b)
            + reject(b, ot_fixture_span(b), 0, GsubMultiple())
            + reject(b, ot_fixture_span(b), WORD16_MODULUS, GsubMultiple())
            + reject(b, @{offset = ~1, length = 30}, 8, GsubMultiple())
            + reject(b, @{offset = 8, length = SIGNED_INT_MAX_VALUE}, 8, GsubMultiple())
    val () = buf_free(b)
in
    errors
        + empty_multiple()
        + change(0, 2)
        + change(2, 0)
        + change(2, 9)
        + change(4, 3)
        + change(6, 0)
        + change(6, 9)
        + change(6, WORD16_MAX_VALUE)
        + change(12, 3)
        + change(18, WORD16_MAX_VALUE)
        + change(20, 8)
end
