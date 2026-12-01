#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"

implement ot_plan_lookup_count(plan) = let
    val+ OtStagePlan(entries, owners, n, m) = plan
in
    n
end

implement ot_plan_owner_count(plan) = let
    val+ OtStagePlan(entries, owners, n, m) = plan
in
    m
end

implement ot_plan_row{kind}{n,m,i}(plan, index) = let
    val+ OtStagePlan(entries, owners, n, m) = plan
    val e = arrayptr_get_at<OtPlanEntry(m)>(entries, index)
in
    @(e.start, e.count)
end

implement ot_plan_lookup{kind}{n,m,i}(plan, index) = let
    val+ OtStagePlan(entries, owners, n, m) = plan
    val e = arrayptr_get_at<OtPlanEntry(m)>(entries, index)
in
    e.lookup
end

implement ot_plan_feature_count{kind}{n,m,i}(plan, index) = let
    val+ OtStagePlan(entries, owners, n, m) = plan
    val e = arrayptr_get_at<OtPlanEntry(m)>(entries, index)
in
    e.count
end

implement ot_plan_owner(plan, start, at) = let
    val+ OtStagePlan(entries, owners, n, m) = plan
    val owner = airlock_int(bufn_get32(owners, start + at))
in
    if owner >= 0 then
        owner
    else let
        val () = println!("event=ot_plan_owner status=rejected reason=negative_owner")
    in
        ~1
    end
end

implement ot_plan_dispose(plan) = let
    val+ ~OtStagePlan(entries, owners, n, m) = plan
in
    mem_array_free(entries, i2sz(n));
    bufn_free(owners)
end

implement ot_layout_dispose(table) = let
    val+ ~OtLayoutStructure(info) = table
in
    ()
end
