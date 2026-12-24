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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_single_contracts.sats"

staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
#include "font/opentype/layout/ot_layout_holder.hats"
#include "font/opentype/tables/opentype_doors.hats"

fun ot_lookup_span_t(b: !Buf, info: OtLayoutInfo, index: int): OtChild = let
    val () = buf_index_borrow(b)
    val r = ot_lookup_span(b, info, index)
    val () = buf_unindex_borrow(b)
in
    r
end

fun subtable(
    b: !Buf,
    s: OtSpan,
    flags: OtLookupFlags,
    glyphs: int,
    input: int,
    output: int
): Nat = let
    val count = ot_fixture_word16(b, s, 4)
    val floor = ((6 + (count * 2)) + (2 * test_miss(not flags.useMarkSet)))
in
    if ieq(count, 0) orelse igt(floor, s.length) then
        1
    else let
        val child = ot_test_child(s, ot_fixture_word16(b, s, 6), floor)
    in
        case+ child.kind of
        | ChildMissing() => 1
        | ChildInvalid() => 1
        | ChildPresent() => single_expect(b, child.span, glyphs, input, output)
    end
end

fun lookup(b: !Buf, info: OtLayoutInfo, glyphs: int, index: int, input: int, output: int): Nat =
    if ilt(index, 0) orelse ige(index, info.lookupCount) then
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
                if ilt(s.length, 6) orelse ine(ot_fixture_word16(b, s, 0), 1) then
                    1
                else
                    case+ ot_lookup_flags_of(ot_fixture_word16(b, s, 2)) of
                    | ~FlagsRejected(e) => 1
                    | ~FlagsAccepted(f) => subtable(b, s, f, glyphs, input, output)
            end
    end

fun rows{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    info: OtLayoutInfo,
    glyphs: int,
    oracle: !Buf,
    i: int,
    total: Nat
): Nat =
    if n = 0 then
        total
    else let
        val at = (2 + (i * 6))
        val index = ot_fixture_read16(oracle, at)
        val input = ot_fixture_read16(oracle, (at + 2))
        val output = ot_fixture_read16(oracle, (at + 4))
        val error: Nat = lookup(b, info, glyphs, index, input, output)
    in
        rows(n - 1, b, info, glyphs, oracle, (i + 1), (total + error))
    end

fun oracle_rows{c:int}(
    count: int(c),
    b: !Buf,
    info: OtLayoutInfo,
    glyphs: int,
    reference: !Buf
): Nat =
    if count >= 0 then
        rows(count, b, info, glyphs, reference, 0, 0)
    else
        1

fun oracle(b: !Buf, info: OtLayoutInfo, glyphs: int, font: SingleTestFont): Nat = let
    val reference = single_font_oracle(font)
    val count = ot_fixture_read16(reference, 0)
    val errors: Nat = oracle_rows(count, b, info, glyphs, reference)
    val () = buf_free(reference)
    val () = println!("event=gsub_single_font oracle_rows=", count, " oracle_errors=", errors)
in
    errors
end

fun header(b: !Buf, s: OtSpan, glyphs: int, font: SingleTestFont): Nat =
    case+ ot_layout_header_parse(b, s) of
    | ~HeaderRejected(e) => 1
    | ~HeaderAccepted(info) =>
        if not(ot_rows_fit(info.lookups, 2, info.lookupCount, 2)) then
            1
        else
            oracle(b, info, glyphs, font)

fun table(b: !Buf, info: SfntInfo, font: SingleTestFont): Nat =
    case+ sfnt_info_table(info, TableGsub()) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(s) => header(b, s, info.glyphs, font)

fun face(face: !SfntFace, font: SingleTestFont): Nat = let
    val+ SfntFace(b, info, _) = face
in
    table(b, info, font)
end

implement single_test_font(path, font) =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(f) => let
            val errors: Nat = face(f, font)
            val () = sfnt_dispose(f)
        in
            errors
        end
