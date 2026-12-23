#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_sequence_lookup_holder.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "font/glyph/core/glyph_sequence_contracts.sats"
#include "font/opentype/lookup_holder/ot_sequence_lookup_holder.hats"
#include "font/opentype/substitution/gsub_sequences_holder.hats"

fun ot_sequence_lookup_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): OtSequenceLookupRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_sequence_lookup_parse(b, span, glyphs, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

(* Test-side reader: an out-of-range index answers ~1, which no fixture glyph equals. *)
fun seq_glyph(b: !Buf, v: GsubSequenceView, i: int): int = let
    val w = v
    and k = airlock_int(i)
in
    if k >= 0 then (
        if k < w.count then
            gsub_sequence_glyph(b, w, k)
        else
            ~1
    ) else
        ~1
end

fun multiple(b: !Buf): Nat = let
    val t = seq_test_table(b, GsubMultiple())
    val a = ot_multiple_lookup_query(b, t, 10)
    and c = ot_multiple_lookup_query(b, t, 11)
    val missing = ot_multiple_lookup_query(b, t, 128)
    and negative = ot_multiple_lookup_query(b, t, ~1)
    val ok =
        gsub_sequence_matched(a.found)
            andalso ieq(a.count, 3)
            andalso ieq(seq_glyph(b, a, 0), 11)
            andalso ieq(seq_glyph(b, a, 1), 0)
            andalso ieq(seq_glyph(b, a, 2), 11)
            andalso gsub_sequence_matched(c.found)
            andalso ieq(c.count, 2)
            andalso ieq(seq_glyph(b, c, 0), 12)
            andalso not(gsub_sequence_matched(missing.found)
                orelse gsub_sequence_matched(negative.found))
    val () = ot_sequence_lookup_dispose(t)
in
    if ok then 0 else 1
end

fun reject{kind:int}(b: !Buf, s: OtSpan, d: GsubSequenceDomain(kind)): Nat =
    case+ ot_sequence_lookup_parse_t(b, s, 128, d) of
    | ~SequenceLookupRejected(e) => 0
    | ~SequenceLookupAccepted(t) => let
            val () = ot_sequence_lookup_dispose(t)
        in
            1
        end

fun cuts{n:nat} .<n>. (left: int(n), b: !Buf, i: Nat, acc: Nat): Nat =
    if left = 0 then
        acc
    else
        cuts(left - 1, b, (i + 1), (acc + reject(b, @{offset = 8, length = i}, GsubMultiple())))

fun changed(at: int, value: int): Nat = let
    val b = seq_test_fixture()
    val () = ot_fixture_put16(b, at, value)
    val errors = reject(b, ot_fixture_span(b), GsubMultiple())
    val () = buf_free(b)
in
    errors
end

fun extended(): Nat = let
    val b = ot_fixture_words(
        "0007 0000 0002 000A 0028 0001 0002 0000 0008 0001 0008 0001 000E 0001 0001 000A 0003 000B 0000 000B 0001 0002 0000 0008 0001 0008 0001 000E 0001 0001 000B 0002 000C 000D"
    )
    val errors = multiple(b)
    val () = ot_fixture_put16(b, 42, 3)
    val mixed = reject(b, ot_fixture_span(b), GsubMultiple())
    val () = ot_fixture_put16(b, 12, 3)
    val other = reject(b, ot_fixture_span(b), GsubMultiple())
    val () = buf_free(b)
in
    errors + mixed + other
end

implement seq_test_cache() = let
    val b = seq_test_fixture()
    val cut_n = airlock_int(buf_len(b) - 8)
    val cut_e = (if cut_n >= 0 then cuts(cut_n, b, 0, 0) else 1): Nat
    val errors = ((multiple(b) + cut_e) + reject(b, ot_fixture_span(b), GsubAlternate()))
    val () = buf_free(b)
in
    errors
        + extended()
        + changed(2, 32)
        + changed(6, 0)
        + changed(24, 0)
        + changed(26, 128)
        + changed(22, 128)
        + changed(38, 0)
end
