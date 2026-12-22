#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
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

datatype FallbackCase =
      NamedOnly
    | MissingDflt
    | SharedDflt

fun modify(b: !Buf, which: FallbackCase): void =
    case+ which of
    | NamedOnly() => ot_fixture_put16(b, 34, 0)
    | MissingDflt() => (ot_fixture_put16(b, 12, 24946); ot_fixture_put16(b, 14, 24930))
    | SharedDflt() => ot_fixture_put16(b, 16, 24)

fun language(b: !Buf, info: OtLayoutInfo, which: FallbackCase): OtChild =
    case+ which of
    | NamedOnly() =>
        ot_language_named(b, ot_script_select_t(b, info, layout_tag("latn")), layout_tag("ENG "))
    | MissingDflt() => ot_language_default_t(b, ot_script_select_t(b, info, layout_tag("zyyy")))
    | SharedDflt() =>
        ot_language_named(b, ot_script_select_t(b, info, layout_tag("arab")), layout_tag("TRK "))

fun inspect{n,m:nat}(plan: !OtStagePlan(1, n, m), which: FallbackCase): Nat =
    case+ which of
    | NamedOnly() =>
        if ieq(ot_plan_lookup_count(plan), 0) then
            0
        else
            1
    | MissingDflt() =>
        if ieq(ot_plan_lookup_count(plan), 0) then
            0
        else
            1
    | SharedDflt() =>
        if ine(ot_plan_lookup_count(plan), 2) then
            1
        else if ine(probe_lookup(plan, 0), 1) orelse ine(probe_lookup(plan, 1), 2) then
            1
        else
            0

fun plan(b: !Buf, t: !OtLayoutTable(1, 0), set: !OtFeatureSet, which: FallbackCase): Nat = let
    val l = language(b, ot_layout_info(t), which)
in
    case+ ot_stage_plan_t(b, t, l, set) of
    | ~PlanRejected(e) => 1
    | ~PlanAccepted(p) => let
            val errors: Nat = inspect(p, which)
            val () = ot_plan_dispose(p)
        in
            errors
        end
end

fun request(b: !Buf, t: !OtLayoutTable(1, 0), which: FallbackCase): Nat =
    case+ ot_feature_set_parse(layout_bytes("kernliga")) of
    | ~FeatureSetRejected(e) => 1
    | ~FeatureSetAccepted(set) => let
            val errors: Nat = plan(b, t, set, which)
            val () = ot_feature_set_dispose(set)
        in
            errors
        end

fun parsed(b: !Buf, which: FallbackCase): Nat =
    case+ ot_layout_parse(
        b,
        ot_fixture_span(b),
        OtSubstitution(),
        @{classes = false, attachments = false, markSets = 0}
    ) of
    | ~LayoutRejected(e) => 1
    | ~LayoutAccepted(t) => let
            val errors: Nat = request(b, t, which)
            val () = ot_layout_dispose(t)
        in
            errors
        end

fun check(which: FallbackCase): Nat = let
    val b = layout_fixture()
    val () = modify(b, which)
    val errors: Nat = parsed(b, which)
    val () = buf_free(b)
in
    errors
end

fun duplicate_script(): Nat = let
    val b = layout_fixture()
    val () = ot_fixture_put16(b, 18, 17478)
    val () = ot_fixture_put16(b, 20, 19540)
    val errors: Nat = layout_reject(
        b,
        ot_fixture_span(b),
        OtSubstitution(),
        @{classes = false, attachments = false, markSets = 0}
    )
    val () = buf_free(b)
in
    errors
end

implement layout_test_fallback() =
    check(NamedOnly()) + check(MissingDflt()) + check(SharedDflt()) + duplicate_script()
