#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
implement ot_plan_lookup_count(plan) = let val+ OtStagePlan(ids,offsets,owners,l,n,m)=plan in n end
(* ids holds lookup indices written by ot_plan_lookup_ids, all below l; checked once on read. *)
implement ot_plan_lookup(plan,index) = let val+ OtStagePlan(ids,offsets,owners,l,n,m)=plan in
  bufn_get32(ids,airlock_below(index,n)) end
implement ot_plan_feature_count(plan,index) = let
  val+ OtStagePlan(ids,offsets,owners,l,n,m)=plan
  val lookup=airlock_below(bufn_get32(ids,airlock_below(index,n)),l)
in isub(bufn_get32(offsets,lookup+1),bufn_get32(offsets,lookup)) end
(* The CSR start is data written by the prefix sum: the owner slot is checked once against m. *)
implement ot_plan_feature(plan,index,owner) = let
  val+ OtStagePlan(ids,offsets,owners,l,n,m)=plan
  val lookup=airlock_below(bufn_get32(ids,airlock_below(index,n)),l)
  val start=bufn_get32(offsets,lookup)
  val count=isub(bufn_get32(offsets,lookup+1),start)
in bufn_get32(owners,airlock_below(iadd(start,airlock_below(owner,airlock_pos(count))),m)) end
implement ot_plan_dispose(plan) = let val+ ~OtStagePlan(a,b,c,l,n,m)=plan in bufn_free(a);bufn_free(b);bufn_free(c) end
implement ot_layout_dispose(table) = let val+ ~OtLayoutStructure(info)=table in () end
