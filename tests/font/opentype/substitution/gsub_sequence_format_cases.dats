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

implement sequence_fixture() =
    ot_fixture_words("0001 000A 0002 0012 001A 0001 0002 0002 0005 0003 0007 0000 0007 0001 0004")

fun view(b: !Buf, v: GsubSequenceView, input: int): Nat =
    if ieq(input, 2) then
        if not(gsub_sequence_matched(v.found)) orelse ine(v.count, 3) then
            1
        else if ine(seq_glyph(b, v, 0), 7)
            orelse ine(seq_glyph(b, v, 1), 0)
            orelse ine(seq_glyph(b, v, 2), 7)
        then
            1
        else
            0
    else if ieq(input, 5) then
        if not(gsub_sequence_matched(v.found)) orelse ine(v.count, 1) then
            1
        else if ine(seq_glyph(b, v, 0), 4) then
            1
        else
            0
    else if gsub_sequence_matched(v.found) orelse ine(v.count, 0) then
        1
    else
        0

fun queries{n:nat}{kind:int} .<n>. (
    n: int(n),
    b: !Buf,
    t: !GsubSequences(kind),
    input: int,
    total: Nat
): Nat =
    if n = 0 then
        total
    else let
        val v = gsub_sequences_query(b, t, input)
    in
        queries(n - 1, b, t, (input + 1), (total + view(b, v, input)))
    end

fun select(b: !Buf, t: !GsubSequences(3), input: int, choice: int, expected: int): Nat = let
    val r = gsub_alternate_select(b, t, input, choice)
    val matched = ieq(input, 2) andalso ige(choice, 1) andalso ile(choice, 3)
in
    if ieq(r.glyph, expected) andalso (gsub_sequence_matched(r.found) = matched) then
        0
    else
        1
end

fun alternatives(b: !Buf): Nat =
    case+ gsub_sequences_parse_t(b, ot_fixture_span(b), 8, GsubAlternate()) of
    | ~SequencesRejected(e) => 1
    | ~SequencesAccepted(t) => let
            val errors: Nat =
                queries(65538, b, t, ~1, 0)
                    + select(b, t, 2, 1, 7)
                    + select(b, t, 2, 2, 0)
                    + select(b, t, 2, 3, 7)
                    + select(b, t, 2, 0, 2)
                    + select(b, t, 2, ~1, 2)
                    + select(b, t, 2, 4, 2)
                    + select(b, t, 3, 1, 3)
            val () = gsub_sequences_dispose(t)
        in
            errors
        end

fun multiple(b: !Buf): Nat =
    case+ gsub_sequences_parse_t(b, ot_fixture_span(b), 8, GsubMultiple()) of
    | ~SequencesRejected(e) => 1
    | ~SequencesAccepted(t) => let
            val errors: Nat = queries(65538, b, t, ~1, 0)
            val () = gsub_sequences_dispose(t)
        in
            errors
        end

fun empty_set(): Nat = let
    val b = ot_fixture_words("0001 0008 0001 000E 0001 0001 0000 0000")
    val errors: Nat =
        case+ gsub_sequences_parse_t(b, ot_fixture_span(b), 1, GsubAlternate()) of
        | ~SequencesRejected(e) => 1
        | ~SequencesAccepted(t) => let
                val v = gsub_sequences_query(b, t, 0)
                val r = gsub_alternate_select(b, t, 0, 1)
                val ok =
                    gsub_sequence_matched(v.found)
                        andalso ieq(v.count, 0)
                        andalso not(gsub_sequence_matched(r.found))
                        andalso ieq(r.glyph, 0)
                val () = gsub_sequences_dispose(t)
            in
                if ok then 0 else 1
            end
    val () = buf_free(b)
in
    errors
end

fun missed(found: [f:bool] GsubSequenceFoundOf(f)): bool =
    case+ found of
    | SequenceMissed() => true
    | SequenceMatched() => false
    | SequenceOutside() => false

fun outside(found: [f:bool] GsubSequenceFoundOf(f)): bool =
    case+ found of
    | SequenceOutside() => true
    | SequenceMatched() => false
    | SequenceMissed() => false

(* The set offsets start at 6 and glyph 2 has the first set, at 18: its offset word and its count changed after
   the parse are neither a sequence nor a missed glyph. *)
fun damaged(b: !Buf, t: !GsubSequences(3), at: int, old: int): bool = let
    val () = ot_fixture_put16(b, at, WORD16_MAX_VALUE)
    val v = gsub_sequences_query(b, t, 2)
    val r = gsub_alternate_select(b, t, 2, 1)
    val n = gsub_sequences_query(b, t, 0)
    val () = ot_fixture_put16(b, at, old)
in
    outside(v.found) andalso outside(r.found) andalso missed(n.found)
end

fun outside_image(b: !Buf): Nat =
    case+ gsub_sequences_parse_t(b, ot_fixture_span(b), 8, GsubAlternate()) of
    | ~SequencesRejected(e) => 1
    | ~SequencesAccepted(t) => let
            val moved = damaged(b, t, 6, 18)
            val counted = damaged(b, t, 18, 3)
            val () = gsub_sequences_dispose(t)
        in
            test_miss(moved andalso counted)
        end

implement sequence_test_formats() = let
    val b = sequence_fixture()
    val errors: Nat = multiple(b) + alternatives(b) + empty_set() + outside_image(b)
    val () = buf_free(b)
    val r = ot_fixture_words(
        "0001 000A 0002 001A 0022 0002 0002 0002 0002 0000 0005 0005 0001 0003 0007 0000 0007 0001 0004"
    )
    val ranges = multiple(r) + alternatives(r)
    val () = buf_free(r)
in
    errors + ranges
end
