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
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/layout/ot_layout_contracts.sats"
#include "font/opentype/layout/ot_layout_plan_probe.hats"
#include "font/opentype/layout/ot_layout_holder.hats"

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

fun ot_stage_plan_requested_t{kind:int}(
    b: !Buf,
    table: !OtLayoutTable(kind, 0),
    language: OtChild,
    set: !OtFeatureSet
): OtPlanRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_stage_plan_requested(b, table, language, set)
    val () = buf_unindex_borrow(b)
in
    r
end

fun inspect{n,m:nat}(p: !OtStagePlan(1, n, m), count: int): Nat =
    if ine(ot_plan_lookup_count(p), count) then
        1
    else if ieq(count, 0) then
        0
    else if ine(probe_lookup(p, 0), 0)
        orelse ine(probe_lookup(p, 1), 1)
        orelse ine(probe_lookup(p, 2), 2)
    then
        1
    else if ine(probe_owner(p, 0, 0), 2)
        orelse ine(probe_owner(p, 1, 0), 1)
        orelse ine(probe_owner(p, 2, 0), 1)
    then
        1
    else
        0

fun requested(b: !Buf, t: !OtLayoutTable(1, 0), l: OtChild, set: !OtFeatureSet, count: int): Nat =
    case+ ot_stage_plan_requested_t(b, t, l, set) of
    | ~PlanRejected(e) => 1
    | ~PlanAccepted(p) => let
            val errors: Nat = inspect(p, count)
            val () = ot_plan_dispose(p)
        in
            errors
        end

fun check(b: !Buf, t: !OtLayoutTable(1, 0), tags: string, count: int): Nat =
    case+ ot_feature_set_parse(layout_bytes(tags)) of
    | ~FeatureSetRejected(e) => 1
    | ~FeatureSetAccepted(set) => let
            val info = ot_layout_info(t)
            val l = ot_language_default_t(b, ot_script_select_t(b, info, layout_tag("latn")))
            val errors: Nat = requested(b, t, l, set, count)
            val () = ot_feature_set_dispose(set)
        in
            errors
        end

implement layout_test_stages() = let
    val b = layout_fixture()
    val errors = (
        case+ ot_layout_parse(
            b,
            ot_fixture_span(b),
            OtSubstitution(),
            @{classes = false, attachments = false, markSets = 0}
        ) of
        | ~LayoutRejected(e) => 1
        | ~LayoutAccepted(t) => let
                val e = check(b, t, "liga", 3) + check(b, t, "", 0) + check(b, t, "kern", 0)
                val () = ot_layout_dispose(t)
            in
                e
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end
