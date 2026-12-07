#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"
staload "data_font/glyph/position/glyph_position_stage.sats"
staload "data_font/sfnt/sfnt.sats"
staload "font/glyph/position/glyph_position_contracts.sats"
staload "font/glyph/position/glyph_position_font_contracts.sats"
staload "font/glyph/core/glyph_nominal_contracts.sats"
#include "font/glyph/position/glyph_position_stage_holder.hats"

fun glyph_position_stage_parse_t_bound{n,m:nat}{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(2, 0),
    plan: !OtStagePlan(2, n, m),
    metadata: !GlyphMetadata,
    selection: GlyphSelection
): GlyphPositionStageRead = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_position_stage_parse(b, table, plan, inner_, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_stage_parse(b, table, plan, h_, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_stage_parse_t{n,m:nat}(
    b: !Buf,
    table: !OtLayoutTable(2, 0),
    plan: !OtStagePlan(2, n, m),
    metadata: !GlyphMetadata,
    selection: GlyphSelection
): GlyphPositionStageRead = let
    val () = buf_index_borrow(b)
    val r = glyph_position_stage_parse_t_bound(b, table, plan, metadata, selection)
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

fun stage_fixture_failed(): GlyphPositionStage = anth_die_box()

fun planned(
    b: !Buf,
    t: !OtLayoutTable(2, 0),
    m: !GlyphMetadata,
    set: !OtFeatureSet
): GlyphPositionStage = let
    val language =
        ot_language_default_t(b, ot_script_select_t(b, ot_layout_info(t), @{code = 1634885986}))
in
    case+ ot_stage_plan_t(b, t, language, set) of
    | ~PlanRejected(e) => stage_fixture_failed()
    | ~PlanAccepted(p) => let
            val result = glyph_position_stage_parse_t(b, t, p, m, position_test_all())
            val () = ot_plan_dispose(p)
        in
            case+ result of
            | ~PositionStageAccepted(stage) => stage
            | ~PositionStageRejected(e) => stage_fixture_failed()
        end
end

fun selected(b: !Buf, t: !OtLayoutTable(2, 0), m: !GlyphMetadata): GlyphPositionStage =
    case+ ot_feature_set_parse(nominal_test_bytes("markmkmk")) of
    | ~FeatureSetRejected(e) => stage_fixture_failed()
    | ~FeatureSetAccepted(set) => let
            val stage = planned(b, t, m, set)
            val () = ot_feature_set_dispose(set)
        in
            stage
        end

implement position_test_stage_build(b, s, m) =
    case+ ot_layout_parse(b, s, OtPositioning(), glyph_metadata_capabilities(m)) of
    | ~LayoutRejected(e) => stage_fixture_failed()
    | ~LayoutAccepted(t) => let
            val stage = selected(b, t, m)
            val () = ot_layout_dispose(t)
        in
            stage
        end

implement position_font_stage(b, info, m) =
    case+ sfnt_info_table(info, TableGpos()) of
    | ~NoSfntTable() => stage_fixture_failed()
    | ~HasSfntTable(s) => position_test_stage_build(b, s, m)
