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
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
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

fun default_plan{n,m:nat}(plan: !OtStagePlan(1, n, m)): Nat =
    if ine(ot_plan_lookup_count(plan), 3) then
        1
    else if ine(probe_lookup(plan, 0), 0)
        orelse ine(probe_lookup(plan, 1), 1)
        orelse ine(probe_lookup(plan, 2), 2)
    then
        1
    else if ine(probe_count(plan, 0), 2)
        orelse ine(probe_count(plan, 1), 1)
        orelse ine(probe_count(plan, 2), 2)
    then
        1
    else if ine(probe_owner(plan, 0, 0), 0)
        orelse ine(probe_owner(plan, 0, 1), 2)
        orelse ine(probe_owner(plan, 1, 0), 1)
        orelse ine(probe_owner(plan, 2, 0), 0)
        orelse ine(probe_owner(plan, 2, 1), 1)
    then
        1
    else
        0

fun named_plan{n,m:nat}(plan: !OtStagePlan(1, n, m)): Nat =
    if ine(ot_plan_lookup_count(plan), 2) then
        1
    else if ine(probe_lookup(plan, 0), 1) orelse ine(probe_lookup(plan, 1), 2) then
        1
    else if ine(probe_count(plan, 0), 1) orelse ine(probe_count(plan, 1), 1) then
        1
    else if ine(probe_owner(plan, 0, 0), 1) orelse ine(probe_owner(plan, 1, 0), 1) then
        1
    else
        0

datatype PlanExpectation =
      DefaultPlan
    | NamedPlan
    | EmptyPlan
    | RequiredPlan
    | FullPlan

fun inspect{n,m:nat}(plan: !OtStagePlan(1, n, m), expected: PlanExpectation): Nat =
    case+ expected of
    | DefaultPlan() => default_plan(plan)
    | NamedPlan() => named_plan(plan)
    | EmptyPlan() =>
        if ieq(ot_plan_lookup_count(plan), 0) then
            0
        else
            1
    | FullPlan() =>
        if ieq(ot_plan_lookup_count(plan), 4) then
            0
        else
            1
    | RequiredPlan() =>
        if ine(ot_plan_lookup_count(plan), 2) then
            1
        else if ine(probe_lookup(plan, 0), 0) orelse ine(probe_lookup(plan, 1), 2) then
            1
        else
            0

fun plan(
    b: !Buf,
    t: !OtLayoutTable(1, 0),
    l: OtChild,
    set: !OtFeatureSet,
    expected: PlanExpectation
): Nat =
    case+ ot_stage_plan_t(b, t, l, set) of
    | ~PlanRejected(e) => 1
    | ~PlanAccepted(p) => let
            val errors: Nat = inspect(p, expected)
            val () = ot_plan_dispose(p)
        in
            errors
        end

fun selected(b: !Buf, t: !OtLayoutTable(1, 0), s: string): Nat =
    case+ ot_feature_set_parse(layout_bytes(s)) of
    | ~FeatureSetRejected(e) => 1
    | ~FeatureSetAccepted(set) => let
            val info = ot_layout_info(t)
            val latin = ot_script_select_t(b, info, layout_tag("latn"))
            val default = ot_language_default_t(b, latin)
            val named = ot_language_named(b, latin, layout_tag("TRK "))
            val fallback = ot_language_named(b, latin, layout_tag("ENG "))
            val dflt = ot_language_default_t(b, ot_script_select_t(b, info, layout_tag("arab")))
            val errors: Nat =
                plan(b, t, default, set, DefaultPlan())
                    + plan(b, t, named, set, NamedPlan())
                    + plan(b, t, fallback, set, DefaultPlan())
                    + plan(b, t, dflt, set, EmptyPlan())
            val () = ot_feature_set_dispose(set)
        in
            errors
        end

fun other(b: !Buf, t: !OtLayoutTable(1, 0), s: string, expected: PlanExpectation): Nat =
    case+ ot_feature_set_parse(layout_bytes(s)) of
    | ~FeatureSetRejected(e) => 1
    | ~FeatureSetAccepted(set) => let
            val info = ot_layout_info(t)
            val l = ot_language_default_t(b, ot_script_select_t(b, info, layout_tag("latn")))
            val errors: Nat = plan(b, t, l, set, expected)
            val () = ot_feature_set_dispose(set)
        in
            errors
        end

fun reject_plan(b: !Buf, t: !OtLayoutTable(1, 0), set: !OtFeatureSet, l: OtChild): Nat =
    case+ ot_stage_plan_t(b, t, l, set) of
    | ~PlanRejected(e) => 0
    | ~PlanAccepted(p) => let
            val () = ot_plan_dispose(p)
        in
            1
        end

fun bad_languages(b: !Buf, t: !OtLayoutTable(1, 0), set: !OtFeatureSet): Nat =
    reject_plan(b, t, set, @{kind = ChildInvalid(), span = @{offset = 0, length = 0}})
        + reject_plan(b, t, set, @{kind = ChildPresent(), span = @{offset = 0, length = 6}})
        + reject_plan(b, t, set, @{kind = ChildPresent(), span = @{offset = 52, length = 5}})
        + reject_plan(
            b,
            t,
            set,
            @{kind = ChildPresent(), span = @{offset = 52, length = SIGNED_INT_MAX_VALUE}}
        )
        + reject_plan(b, t, set, @{kind = ChildPresent(), span = @{offset = 8, length = 10}})
        + plan(b, t, @{kind = ChildMissing(), span = @{offset = 0, length = 0}}, set, EmptyPlan())

fun boundaries(b: !Buf, t: !OtLayoutTable(1, 0)): Nat =
    case+ ot_feature_set_parse(layout_bytes("liga")) of
    | ~FeatureSetRejected(e) => 1
    | ~FeatureSetAccepted(set) => let
            val errors: Nat = bad_languages(b, t, set)
            val () = ot_feature_set_dispose(set)
        in
            errors
        end

fun invalid_child(c: OtChild): Nat =
    case+ c.kind of
    | ChildInvalid() => 0
    | ChildMissing() => 1
    | ChildPresent() => 1

fun subtable_child(b: !Buf, span: OtSpan): OtChild = let
    val () = buf_index_borrow(b)
    val c = ot_lookup_subtable_child_in(b, span, 8, 0)
    val r: OtChild = @{kind = c.kind, span = c.span}
    val () = buf_unindex_borrow(b)
in
    r
end

(* A script shorter than its head and a subtable word outside its lookup or the image are invalid children.
   The refusal is the answer alone: the core prints no line (the test fails on one, LayoutTests.cmake). *)
fun quiet_refusals(b: !Buf): Nat =
    invalid_child(ot_language_default_t(
        b,
        @{kind = ChildPresent(), span = @{offset = 0, length = 3}}
    ))
        + invalid_child(subtable_child(b, @{offset = 0, length = 7}))
        + invalid_child(subtable_child(b, @{offset = 0, length = SIGNED_INT_MAX_VALUE}))

fun run(b: !Buf): Nat =
    case+ ot_layout_parse(
        b,
        ot_fixture_span(b),
        OtSubstitution(),
        @{classes = false, attachments = false, markSets = 0}
    ) of
    | ~LayoutRejected(e) => 1
    | ~LayoutAccepted(t) => let
            val errors: Nat =
                selected(b, t, "liga")
                    + selected(b, t, "ligakernliga")
                    + other(b, t, "", RequiredPlan())
                    + other(b, t, "rligliga", FullPlan())
                    + boundaries(b, t)
                    + quiet_refusals(b)
            val () = ot_layout_dispose(t)
        in
            errors
        end

implement layout_test_selection() = let
    val b = layout_fixture()
    val errors: Nat = run(b)
    val () = buf_free(b)
in
    errors
end
