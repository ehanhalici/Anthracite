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
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_header.sats"
staload "data_font/opentype/definition/gdef_attach_types.sats"
staload "data_font/opentype/definition/gdef_attach.sats"
staload "data_font/opentype/position/gpos_value_work.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/definition/gdef_contracts.sats"
#include "font/opentype/tables/opentype_doors.hats"
#include "font/opentype/definition/gdef_attach_holder.hats"

fun gdef_attach_counted{n:nat}(
    b: !BufN(n),
    header: GdefHeaderInfo,
    glyphs: int
): GdefAttachRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        gdef_attach_parse(b, header, g)
    else
        GdefAttachRejected(ot_error(OtGlyphDomain(), header.span))
end

fun gdef_attach_parse_t(b: !Buf, header: GdefHeaderInfo, glyphs: int): GdefAttachRead = let
    val () = buf_index_borrow(b)
    val r = gdef_attach_counted(b, header, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gdef_carets_counted{n:nat}(
    b: !BufN(n),
    header: GdefHeaderInfo,
    glyphs: int
): GdefLigCaretsRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        gdef_carets_parse(b, header, g)
    else
        GdefLigCaretsRejected(ot_error(OtGlyphDomain(), header.span))
end

fun gdef_carets_parse_t(b: !Buf, header: GdefHeaderInfo, glyphs: int): GdefLigCaretsRead = let
    val () = buf_index_borrow(b)
    val r = gdef_carets_counted(b, header, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gdef_attach_point_t(b: !Buf, attach: !GdefAttachList, glyph: int): GdefAttachPoint = let
    val () = buf_index_borrow(b)
    val r = gdef_attach_point(b, attach, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gdef_carets_ligature_t(b: !Buf, carets: !GdefLigCarets, glyph: int): GdefLigGlyph = let
    val () = buf_index_borrow(b)
    val r = gdef_carets_ligature(b, carets, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gdef_caret_value_t(
    b: !Buf,
    carets: !GdefLigCarets,
    lig: GdefLigGlyph,
    index: int
): GdefCaretValue = let
    val () = buf_index_borrow(b)
    val r = gdef_caret_value(b, carets, lig, index)
    val () = buf_unindex_borrow(b)
in
    r
end

fun caret_kind_code(k: GdefCaretKind): int =
    case+ k of
    | CaretCoordinate() => 1
    | CaretContour() => 2
    | CaretDevice() => 3
    | CaretInvalid() => 0

fun checked(b: !Buf, h: GdefHeaderInfo): Nat =
    case+ gdef_attach_parse_t(b, h, 16) of
    | ~GdefAttachRejected(e) => 1
    | ~GdefAttachAccepted(list) => let
            val count = gdef_attach_count(list)
            val first = gdef_attach_point_t(b, list, 1)
            val absent = gdef_attach_point_t(b, list, 99)
            val second = gdef_attach_point_t(b, list, 3)
            val () = gdef_attach_dispose(list)
            val ok =
                ieq(count, 2)
                    andalso ieq(first.count, 3)
                    andalso ieq(first.span.offset, 52)
                    andalso ieq(second.count, 1)
                    andalso ieq(absent.count, 0)
        in
            if ok then 0 else 1
        end

fun attach_case(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) => checked(b, h)
    val () = buf_free(b)
in
    errors
end

fun attach_absent(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) =>
            case+ gdef_attach_parse_t(b, h, 16) of
            | ~GdefAttachRejected(e) => 1
            | ~GdefAttachAccepted(a) => let
                    val count = gdef_attach_count(a)
                    val point = gdef_attach_point_t(b, a, 3)
                    val empty = ieq(count, 0) andalso ieq(point.count, 0)
                    val () = gdef_attach_dispose(a)
                in
                    if empty then 0 else 1
                end
    val () = buf_free(b)
in
    errors
end

fun attach_reject(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 0
        | ~GdefHeaderAccepted(h) =>
            case+ gdef_attach_parse_t(b, h, 16) of
            | ~GdefAttachRejected(e) => 0
            | ~GdefAttachAccepted(a) => let
                    val () = gdef_attach_dispose(a)
                in
                    1
                end
    val () = buf_free(b)
in
    errors
end

fun carets_checked(b: !Buf, h: GdefHeaderInfo): Nat =
    case+ gdef_carets_parse_t(b, h, 16) of
    | ~GdefLigCaretsRejected(e) => 1
    | ~GdefLigCaretsAccepted(carets) => let
            val count = gdef_carets_count(carets)
            val lig = gdef_carets_ligature_t(b, carets, 5)
            val absent = gdef_carets_ligature_t(b, carets, 99)
            val coordinate = gdef_caret_value_t(b, carets, lig, 0)
            val contour = gdef_caret_value_t(b, carets, lig, 1)
            val device = gdef_caret_value_t(b, carets, lig, 2)
            val beyond = gdef_caret_value_t(b, carets, lig, 7)
            val () = gdef_carets_dispose(carets)
            val ok =
                ieq(count, 1)
                    andalso ieq(lig.carets, 3)
                    andalso ieq(lig.span.offset, 56)
                    andalso ieq(absent.carets, 0)
                    andalso ieq(caret_kind_code(coordinate.kind), 1)
                    andalso ieq(coordinate.value, ~40)
                    andalso ieq(caret_kind_code(contour.kind), 2)
                    andalso ieq(contour.value, 7)
                    andalso ieq(caret_kind_code(device.kind), 3)
                    andalso igt(device.device.length, 0)
                    andalso ieq(caret_kind_code(beyond.kind), 0)
                    andalso ieq(beyond.value, 0)
        in
            if ok then 0 else 1
        end

fun carets_case(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) => carets_checked(b, h)
    val () = buf_free(b)
in
    errors
end

fun carets_absent(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) =>
            case+ gdef_carets_parse_t(b, h, 16) of
            | ~GdefLigCaretsRejected(e) => 1
            | ~GdefLigCaretsAccepted(c) => let
                    val lig = gdef_carets_ligature_t(b, c, 5)
                    val value = gdef_caret_value_t(b, c, lig, 0)
                    val empty =
                        ieq(gdef_carets_count(c), 0)
                            andalso ieq(lig.carets, 0)
                            andalso ieq(value.value, 0)
                    val () = gdef_carets_dispose(c)
                in
                    if empty then 0 else 1
                end
    val () = buf_free(b)
in
    errors
end

fun carets_reject(s: string): Nat = let
    val b = ot_fixture_words(s)
    val errors: Nat =
        case+ gdef_header_parse(b, ot_fixture_span(b)) of
        | ~GdefHeaderRejected(e) => 0
        | ~GdefHeaderAccepted(h) =>
            case+ gdef_carets_parse_t(b, h, 16) of
            | ~GdefLigCaretsRejected(e) => 0
            | ~GdefLigCaretsAccepted(c) => let
                    val () = gdef_carets_dispose(c)
                in
                    1
                end
    val () = buf_free(b)
in
    errors
end

implement gdef_test_attach() =
    attach_case(
        "0001 0000 0000 0018 0000 0000 0000 0000 0000 0000 0000 0000 000C 0002 0014 001C 0000 0000 0001 0002 0001 0003 0003 0001 0003 0005 0001 0009"
    )
        + attach_absent("0001 0000 0000 0000 0000 0000")
        + attach_reject("0001 0000 0000 0006 0000 0000 0002 0002 0000 0000 000E 0000")
        + attach_reject("0001 0000 0000 0006 0000 0000 0001 0001 0000 0000 000E 0000")
        + attach_reject("0001 0000 0000 0004 0000 0000 0001 0002 0000 0000 000A 0000")
        + carets_case(
            "0001 0000 0000 0000 0018 0000 0000 0000 0000 0000 0000 0000 000A 0001 0000 0018 0000 0001 0001 0005 0000 0000 0000 0000 0003 0010 0016 001E 0000 0000 0000 0000 0001 FFD8 0000 0002 0007 0000 0000 0003 0012 0030 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0000 0002 0010 0030 0001 0008"
        )
        + carets_absent("0001 0000 0000 0000 0000 0000")
        + carets_reject("0001 0000 0000 0000 0006 0000 0002 0001 0000 0000 0016 0000")
        + carets_reject("0001 0000 0000 0000 0006 0000 0001 0001 0000 0000 0016 0000")
        + carets_reject("0001 0000 0000 0000 0004 0000 0001 0001 0000 0000 0014 0000")
