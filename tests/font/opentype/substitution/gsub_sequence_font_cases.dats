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
staload "os/files.sats"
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
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
#include "font/opentype/layout/ot_layout_holder.hats"
#include "font/opentype/substitution/gsub_sequences_holder.hats"
#include "font/opentype/tables/opentype_doors.hats"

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

fun ot_lookup_span_t(b: !Buf, info: OtLayoutInfo, index: int): OtChild = let
    val () = buf_index_borrow(b)
    val r = ot_lookup_span(b, info, index)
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

fun view_glyphs{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    v: GsubSequenceView,
    oracle: !Buf,
    at: int,
    i: int,
    acc: Nat
): Nat =
    if n = 0 then
        acc
    else let
        val expected = ot_fixture_read16(oracle, (at + (i * 2)))
        val actual = seq_glyph(b, v, i)
    in
        view_glyphs(n - 1, b, v, oracle, at, (i + 1), (acc + test_miss(ieq(expected, actual))))
    end

fun payload{kind,c:int}(
    b: !Buf,
    s: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind),
    oracle: !Buf,
    at: int,
    input: int,
    count: int(c)
): Nat =
    case+ gsub_sequences_parse_t(b, s, glyphs, domain) of
    | ~SequencesRejected(e) => 1
    | ~SequencesAccepted(t) => let
            val v = gsub_sequences_query(b, t, input)
            val errors: Nat =
                if not(gsub_sequence_matched(v.found)) orelse ine(v.count, count) then
                    1
                else if count >= 0 then
                    view_glyphs(count, b, v, oracle, at, 0, 0)
                else
                    1
            val () = gsub_sequences_dispose(t)
        in
            errors
        end

fun payload_of{c:int}(
    b: !Buf,
    s: OtSpan,
    glyphs: int,
    raw: int,
    oracle: !Buf,
    at: int,
    input: int,
    count: int(c)
): Nat =
    case+ raw of
    | 2 => payload(b, s, glyphs, GsubMultiple(), oracle, at, input, count)
    | 3 => payload(b, s, glyphs, GsubAlternate(), oracle, at, input, count)
    | _ => 1

fun lookup(b: !Buf, info: OtLayoutInfo, glyphs: int, oracle: !Buf, at: int): Nat = let
    val index = ot_fixture_read16(oracle, (at + 2))
    val raw = ot_fixture_read16(oracle, at)
    val input = ot_fixture_read16(oracle, (at + 4))
    val count = ot_fixture_read16(oracle, (at + 6))
in
    if ige(index, info.lookupCount) then
        1
    else let
        val child = ot_lookup_span_t(b, info, index)
    in
        case+ child.kind of
        | ChildMissing() => 1
        | ChildInvalid() => 1
        | ChildPresent() => let
                val s = child.span
            in
                if ilt(s.length, 8)
                    orelse ine(ot_fixture_word16(b, s, 0), raw)
                    orelse ine(ot_fixture_word16(b, s, 4), 1)
                then
                    1
                else let
                    val target = ot_test_child(s, ot_fixture_word16(b, s, 6), 8)
                in
                    case+ target.kind of
                    | ChildMissing() => 1
                    | ChildInvalid() => 1
                    | ChildPresent() =>
                        payload_of(b, target.span, glyphs, raw, oracle, (at + 8), input, count)
                end
            end
    end
end

fun rows{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    info: OtLayoutInfo,
    glyphs: int,
    oracle: !Buf,
    at: int,
    acc: Nat
): Nat =
    if n = 0 then
        acc
    else let
        val count = ot_fixture_read16(oracle, (at + 6))
        val errors: Nat = lookup(b, info, glyphs, oracle, at)
    in
        rows(n - 1, b, info, glyphs, oracle, (at + (8 + (count * 2))), (acc + errors))
    end

fun reference(b: !Buf, info: OtLayoutInfo, glyphs: int): Nat = let
    val oracle = ot_fixture_words(
        "0007 0003 0001 008C 0002 00A0 0084 0002 000F 0266 0002 000E 0141 0002 0010 02EA 0002 003C 0137 0002 0017 000E 0001 0013 0002 0018 000E 0001 0010 0002 0019 0008 0001 0009 0002 001C 02D9 0001 0030"
    )
    val errors: Nat = rows(7, b, info, glyphs, oracle, 2, 0)
    val () = buf_free(oracle)
in
    errors
end

fun gsub(b: !Buf, info: SfntInfo): Nat =
    case+ sfnt_info_table(info, TableGsub()) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(s) =>
        case+ ot_layout_header_parse(b, s) of
        | ~HeaderRejected(e) => 1
        | ~HeaderAccepted(h) =>
            if not(ot_rows_fit(h.lookups, 2, h.lookupCount, 2)) then
                1
            else
                reference(b, h, info.glyphs)

fun face(face: !SfntFace): Nat = let
    val+ SfntFace(b, info, _) = face
in
    gsub(b, info)
end

implement sequence_test_fonts(path) =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(f) => let
            val errors: Nat = face(f)
            val () = sfnt_dispose(f)
        in
            errors
        end
