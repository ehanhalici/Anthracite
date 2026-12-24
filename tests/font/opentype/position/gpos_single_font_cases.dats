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
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_value_contracts.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
staload "font/opentype/position/gpos_single_contracts.sats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
#include "font/opentype/position/gpos_test_single.hats"
#include "font/opentype/layout/ot_layout_holder.hats"
#include "font/opentype/tables/opentype_doors.hats"

fun gpos_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): TestSingleRead =
    test_single_parse(b, span, glyphs)

fun ot_lookup_span_t(b: !Buf, info: OtLayoutInfo, index: int): OtChild = let
    val () = buf_index_borrow(b)
    val r = ot_lookup_span(b, info, index)
    val () = buf_unindex_borrow(b)
in
    r
end

fun sample(b: !Buf, t: !TestSingle, gid: int): Nat = let
    val r = test_single_query(b, t, gid)
in
    if r.matched
        andalso ieq(r.value.units.xAdvance, ~1233)
        andalso ieq(r.value.units.xPlace, 0)
        andalso ieq(r.value.units.yPlace, 0)
        andalso ieq(r.value.units.yAdvance, 0)
    then
        0
    else
        1
end

fun payload(b: !Buf, s: OtSpan, glyphs: int, a: int, c: int, d: int): Nat =
    case+ gpos_single_parse_t(b, s, glyphs) of
    | ~TestSingleRejected(e) => 1
    | ~TestSingleAccepted(t) => let
            val errors: Nat = sample(b, t, a) + sample(b, t, c) + sample(b, t, d)
            val () = test_single_dispose(t)
        in
            errors
        end

fun lookup(b: !Buf, h: OtLayoutInfo, glyphs: int, index: int, a: int, c: int, d: int): Nat = let
    val root = ot_lookup_span_t(b, h, index)
in
    case+ root.kind of
    | ChildMissing() => 1
    | ChildInvalid() => 1
    | ChildPresent() => let
            val s = root.span
            val child = ot_test_child(s, ot_fixture_word16(b, s, 6), 8)
        in
            if ine(ot_fixture_word16(b, s, 0), 1) orelse ine(ot_fixture_word16(b, s, 4), 1) then
                1
            else
                case+ child.kind of
                | ChildMissing() => 1
                | ChildInvalid() => 1
                | ChildPresent() => payload(b, child.span, glyphs, a, c, d)
        end
end

fun face(f: !SfntFace): Nat = let
    val+ SfntFace(b, info, _) = f
in
    case+ sfnt_info_table(info, TableGpos()) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(s) =>
        case+ ot_layout_header_parse(b, s) of
        | ~HeaderRejected(e) => 1
        | ~HeaderAccepted(h) =>
            lookup(b, h, info.glyphs, 7, 648, 649, 712)
                + lookup(b, h, info.glyphs, 9, 1232, 1235, 1248)
end

implement gpos_single_test_font(path) =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(f) => let
            val errors: Nat = face(f)
            val () = sfnt_dispose(f)
        in
            errors
        end
