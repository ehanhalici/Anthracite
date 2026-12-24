#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/layout/ot_layout_contracts.sats"

staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_header.sats"
staload "data_font/opentype/definition/gdef_classes.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
#include "font/opentype/tables/opentype_doors.hats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun marks_bound{n:nat}(b: !BufN(n), h: GdefHeaderInfo, glyphs: int): GdefMarksRead =
    case+ gdef_header_bind{n}(b, h) of
    | ~None_vt() => GdefMarksRejected(ot_error(OtBounds(), h.span))
    | ~Some_vt(bound) => let
            val g = ot_glyph_domain_of(glyphs)
        in
            if g > 0 then
                gdef_marks_parse_n(b, bound, g)
            else
                GdefMarksRejected(ot_error(OtGlyphDomain(), h.span))
        end

fun gdef_marks_parse_t(b: !Buf, h: GdefHeaderInfo, glyphs: int): GdefMarksRead = let
    val () = buf_index_borrow(b)
    val r = marks_bound(b, h, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun contains_bound{nb:nat}(b: !BufN(nb), sets: !GdefMarkSets, index: int, gid: int): bool = let
    val len = bufn_len(b)
    val i = ot_glyph_domain_of(index)
    and g = ot_glyph_domain_of(gid)
in
    if not(ieq(i, index) andalso ieq(g, gid)) then
        false
    else if gdef_mark_image(sets) = len then
        gdef_mark_contains_n(b, sets, i, g)
    else
        false
end

fun gdef_mark_contains_t(b: !Buf, sets: !GdefMarkSets, index: int, gid: int): bool = let
    val () = buf_index_borrow(b)
    val r = contains_bound(b, sets, index, gid)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_language_default_t(b: !Buf, script: OtChild): OtChild = let
    val () = buf_index_borrow(b)
    val r = ot_language_default(b, script)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_script_select_t(b: !Buf, info: OtLayoutInfo, tag: OtTag): OtChild = let
    val () = buf_index_borrow(b)
    var li: OtLayoutInfo = info
    val r = ot_script_select(b, li, tag)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_stage_plan_t{kind:int}(
    b: !Buf,
    table: !OtLayoutTable(kind, 0),
    language: OtChild,
    set: !OtFeatureSet
): OtPlanRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_stage_plan(b, table, language, set)
    val () = buf_unindex_borrow(b)
in
    r
end

fun plan{kind:int}(
    b: !Buf,
    t: !OtLayoutTable(kind, 0),
    font: LayoutTestFont,
    domain: OtLayoutDomain(kind),
    set: !OtFeatureSet
): Nat = let
    val info = ot_layout_info(t)
    val script = layout_font_script(font)
    val s = ot_script_select_t(b, info, script)
    val l = ot_language_default_t(b, s)
in
    case+ ot_stage_plan_t(b, t, l, set) of
    | ~PlanRejected(e) => 1
    | ~PlanAccepted(p) => let
            val count = ot_plan_lookup_count(p)
            val errors: Nat = layout_font_plan_check(p, font, domain)
            val () = println!(
                "event=ot_layout_font script=",
                script.code,
                " table_lookups=",
                info.lookupCount,
                " selected_lookups=",
                count,
                " oracle_errors=",
                errors
            )
            val () = ot_plan_dispose(p)
        in
            errors
        end
end

fun features{kind:int}(
    b: !Buf,
    t: !OtLayoutTable(kind, 0),
    font: LayoutTestFont,
    domain: OtLayoutDomain(kind)
): Nat =
    case+ ot_feature_set_parse(layout_bytes("ccmpligarligcaltinitmedifinaisolkernmarkmkmk")) of
    | ~FeatureSetRejected(e) => 1
    | ~FeatureSetAccepted(set) => let
            val errors: Nat = plan(b, t, font, domain, set)
            val () = ot_feature_set_dispose(set)
        in
            errors
        end

fun table{kind:int}(
    b: !Buf,
    info: SfntInfo,
    tag: SfntTable,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities,
    font: LayoutTestFont
): Nat =
    case+ sfnt_info_table(info, tag) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(s) =>
        case+ ot_layout_parse(b, s, domain, caps) of
        | ~LayoutRejected(e) => let
                val () = println!(
                    "event=ot_layout_font_rejected table_offset=",
                    s.offset,
                    " error_offset=",
                    e.offset
                )
            in
                1
            end
        | ~LayoutAccepted(t) => let
                val errors: Nat = features(b, t, font, domain)
                val () = ot_layout_dispose(t)
            in
                errors
            end

fun tables(b: !Buf, info: SfntInfo, caps: OtGdefCapabilities, font: LayoutTestFont): Nat =
    table(b, info, TableGsub(), OtSubstitution(), caps, font)
        + table(b, info, TableGpos(), OtPositioning(), caps, font)

fun marks(
    b: !Buf,
    info: SfntInfo,
    h: GdefHeaderInfo,
    c: GdefClassMetadata,
    font: LayoutTestFont
): Nat =
    case+ gdef_marks_parse_t(b, h, info.glyphs) of
    | ~GdefMarksRejected(e) => 1
    | ~GdefMarksAccepted(sets) => let
            val caps = @{
                classes = c.defined,
                attachments = c.attachmentDefined,
                markSets = gdef_mark_set_count(sets)
            }
            val errors: Nat = tables(b, info, caps, font)
            val () = gdef_marks_dispose(sets)
        in
            errors
        end

fun classes(b: !Buf, info: SfntInfo, h: GdefHeaderInfo, font: LayoutTestFont): Nat =
    if info.glyphs < 1 then
        1
    else
        case+ gdef_classes_parse(b, h, info.glyphs) of
        | ~GdefClassRejected(e) => 1
        | ~GdefClassAccepted(c) => marks(b, info, h, c, font)

fun gdef(b: !Buf, info: SfntInfo, font: LayoutTestFont): Nat =
    case+ sfnt_info_table(info, TableGdef()) of
    | ~NoSfntTable() => tables(b, info, @{classes = false, attachments = false, markSets = 0}, font)
    | ~HasSfntTable(s) =>
        case+ gdef_header_parse(b, s) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) => classes(b, info, h, font)

fun face(face: !SfntFace, font: LayoutTestFont): Nat = let
    val+ SfntFace(b, info, _) = face
in
    gdef(b, info, font)
end

implement layout_test_font(path, font) =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(f) => let
            val errors: Nat = face(f, font)
            val () = sfnt_dispose(f)
        in
            errors
        end
