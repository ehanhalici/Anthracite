#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "font/opentype/substitution/gsub_single_contracts.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_single_lookup_holder.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
#include "font/opentype/lookup_holder/ot_single_lookup_holder.hats"
#include "font/opentype/layout/ot_layout_holder.hats"
#include "font/opentype/substitution/gsub_single_holder.hats"

fun glyph_metadata_parse_t(b: !Buf, gdef: OtChild, font: int, glyphs: int): GlyphMetadataRead = let
    val () = buf_index_borrow(b)
    val r = glyph_metadata_parse(b, gdef, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubSingleRead = let
    val () = buf_index_borrow(b)
    val r = gsub_single_parse(b, span, glyphs)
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

fun ot_single_lookup_parse_t(b: !Buf, span: OtSpan, glyphs: int): OtSingleLookupRead = let
    val () = buf_index_borrow(b)
    val r = ot_single_lookup_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun cached(
    b: !Buf,
    s: OtSpan,
    metadata: !GlyphMetadata,
    glyphs: int,
    input: int,
    output: int
): Nat =
    case+ ot_single_lookup_parse_t(b, s, glyphs) of
    | ~SingleLookupRejected(e) => 1
    | ~SingleLookupAccepted(t) => let
            val result = ot_single_lookup_query(b, t, input)
            val ok = result.matched andalso ieq(result.glyph, output)
            val errors = pass_font_lookup(b, t, metadata, glyphs, input, output)
            val () = ot_single_lookup_dispose(t)
        in
            (errors + test_miss(ok))
        end

fun primitive(b: !Buf, s: OtSpan, glyphs: int, input: int, output: int): Nat =
    case+ gsub_single_parse_t(b, s, glyphs) of
    | ~SingleRejected(e) => 1
    | ~SingleAccepted(t) => let
            val errors = pass_font_run(b, t, glyphs, input, output)
            val () = gsub_single_dispose(t)
        in
            errors
        end

fun subtable(
    b: !Buf,
    s: OtSpan,
    metadata: !GlyphMetadata,
    glyphs: int,
    input: int,
    output: int
): Nat =
    if ilt(s.length, 8)
        orelse ine(ot_fixture_word16(b, s, 0), 1)
        orelse ilt(ot_fixture_word16(b, s, 4), 1)
    then
        1
    else
        case+ ot_lookup_flags_of(ot_fixture_word16(b, s, 2)) of
        | ~FlagsRejected(e) => 1
        | ~FlagsAccepted(f) => let
                val floor =
                    iadd((6 + imul(ot_fixture_word16(b, s, 4), 2)), if f.useMarkSet then 2 else 0)
                val child = ot_optional_child(s, ot_fixture_word16(b, s, 6), floor)
            in
                case+ child.kind of
                | ChildMissing() => 1
                | ChildInvalid() => 1
                | ChildPresent() =>
                    primitive(b, child.span, glyphs, input, output)
                        + cached(b, s, metadata, glyphs, input, output)
            end

fun rows{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    info: OtLayoutInfo,
    metadata: !GlyphMetadata,
    glyphs: int,
    reference: !Buf,
    i: int,
    acc: Nat
): Nat =
    if n = 0 then
        acc
    else let
        val at = (2 + imul(i, 6))
        val child = ot_lookup_span_t(b, info, ot_fixture_read16(reference, at))
        val errors = (
            case+ child.kind of
            | ChildMissing() => 1
            | ChildInvalid() => 1
            | ChildPresent() => subtable(
                    b,
                    child.span,
                    metadata,
                    glyphs,
                    ot_fixture_read16(reference, (at + 2)),
                    ot_fixture_read16(reference, (at + 4))
                )
        ): Nat
    in
        rows(n - 1, b, info, metadata, glyphs, reference, (i + 1), (acc + errors))
    end

fun checked_rows(
    count: int,
    b: !Buf,
    info: OtLayoutInfo,
    metadata: !GlyphMetadata,
    glyphs: int,
    reference: !Buf
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        rows(n, b, info, metadata, glyphs, reference, 0, 0)
    else
        1
end

fun oracle(
    b: !Buf,
    info: OtLayoutInfo,
    metadata: !GlyphMetadata,
    glyphs: int,
    font: SingleTestFont
): Nat = let
    val reference = single_font_oracle(font)
    val count = ot_fixture_read16(reference, 0)
    val errors = checked_rows(count, b, info, metadata, glyphs, reference)
    val () = buf_free(reference)
    val () = println!("event=glyph_pass_font oracle_rows=", count, " oracle_errors=", errors)
in
    errors
end

fun table(b: !Buf, info: SfntInfo, metadata: !GlyphMetadata, font: SingleTestFont): Nat =
    case+ sfnt_info_table(info, TableGsub()) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(s) =>
        case+ ot_layout_header_parse(b, s) of
        | ~HeaderRejected(e) => 1
        | ~HeaderAccepted(layout) => oracle(b, layout, metadata, info.glyphs, font)

fun gdef(b: !Buf, info: SfntInfo): OtChild =
    case+ sfnt_info_table(info, TableGdef()) of
    | ~NoSfntTable() => @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
    | ~HasSfntTable(s) => @{kind = ChildPresent(), span = s}

fun face(f: !SfntFace, font: SingleTestFont): Nat = let
    val+ SfntFace(b, info, _) = f
in
    case+ glyph_metadata_parse_t(b, gdef(b, info), 3, info.glyphs) of
    | ~GlyphMetadataRejected(e) => 1
    | ~GlyphMetadataAccepted(metadata) => let
            val errors = table(b, info, metadata, font)
            val () = glyph_metadata_dispose(metadata)
        in
            errors
        end
end

implement pass_test_font(path, font) =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(f) => let
            val errors = face(f, font)
            val () = sfnt_dispose(f)
        in
            errors
        end
