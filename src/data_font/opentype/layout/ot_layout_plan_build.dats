#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/layout/ot_layout_plan_work.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
(* offsets[i] for i < l into cursors[i]: i + n = l. *)
fun copy {c1,c2,l,i,n:nat | 4*(l+1) <= c1; 4*l <= c2; i+n == l} .<n>. (n: int(n),source: !BufN(c1),output: !BufN(c2),lookups: int(l),i: int(i)): void =
  if n = 0 then () else let val ()=bufn_set32(output,i,bufn_get32(source,i)) in copy(n-1,source,output,lookups,i+1) end

(* n words; one spare byte keeps an empty table allocated. *)
fun words_store {n:nat}(n: int(n)): [c:nat | 4*n <= c] BufN(c) =
  if n = 0 then bufn_make(1) else bufn_make(4*n)

(* Counts and prefix sums come from the same edge traversal, so they agree; a disagreement
   rejects the table (OtFormat) after releasing the work tables. *)
fun reject_plan{kind:int}{c1,c2,c3,c4,c5:nat}(info: OtLayoutInfo,counts: BufN(c1),offsets: BufN(c2),ids: BufN(c3),
  owners: BufN(c4),cursors: BufN(c5)): OtPlanRead(kind) = let
  val ()=bufn_free(counts) and ()=bufn_free(offsets) and ()=bufn_free(ids) and ()=bufn_free(owners)
  val ()=bufn_free(cursors)
in PlanRejected(ot_error(OtFormat(),info.span)) end

fun build{kind:int}(b: !Buf,info: OtLayoutInfo,selected: !OtFeatureSelection): OtPlanRead(kind) = let
  val l=airlock_nat(info.lookupCount)
  val counts=words_store(l)
  val seen=words_store(l)
  val total=ot_plan_count_edges(b,info,selected,l,counts,seen)
  val ()=bufn_free(seen)
  val offsets=words_store(l+1)
  val ids=words_store(l)
  val size=ot_plan_lookup_ids(counts,ids,l)
  val m=airlock_nat(total)
  val owners=words_store(m)
  val cursors=words_store(l)
  val checked=ot_plan_prefix(counts,offsets,l)
in
  if ine(checked,total) then reject_plan(info,counts,offsets,ids,owners,cursors)
  else let
    val ()=copy(l,offsets,cursors,l,0)
    val seen=words_store(l)
    val ()=ot_plan_fill(b,info,selected,l,cursors,seen,owners,m)
    val ()=bufn_free(counts) and ()=bufn_free(seen) and ()=bufn_free(cursors)
  in PlanAccepted(OtStagePlan(ids,offsets,owners,l,size,m)) end
end

fun finish{kind:int}(b: !Buf,info: OtLayoutInfo,selection: OtFeatureSelection,cost: int): OtPlanRead(kind) =
  if ilt(cost,0) then let val ()=ot_plan_selection_dispose(selection)
    in PlanRejected(ot_error(OtCapacity(),info.span)) end
  else let
    val result: OtPlanRead(kind)=build(b,info,selection)
    val ()=ot_plan_selection_dispose(selection)
  in result end

fun selected{kind:int}(b: !Buf,info: OtLayoutInfo,language: OtChild,set: !OtFeatureSet): OtPlanRead(kind) = let
  val selection=ot_plan_selection(b,info,language,set)
  val cost=ot_plan_reference_cost(b,info,selection)
in finish(b,info,selection,cost) end
fun requested{kind:int}(b: !Buf,info: OtLayoutInfo,language: OtChild,set: !OtFeatureSet): OtPlanRead(kind) = let
  val selection=ot_plan_selection_requested(b,info,language,set)
  val cost=ot_plan_reference_cost(b,info,selection)
in finish(b,info,selection,cost) end

fun validate_language(b: !Buf,info: OtLayoutInfo,language: OtChild): Option_vt(OtError) =
  case+ language.kind of
  | ChildMissing() => None_vt()
  | ChildInvalid() => Some_vt(ot_error(OtBounds(),language.span))
  | ChildPresent() => let val span=language.span in
    if not(ot_span_valid(b,span)) orelse ilt(span.offset,info.span.offset)
      orelse igt(span.offset,iadd(info.span.offset,info.span.length))
      orelse igt(span.length,isub(iadd(info.span.offset,info.span.length),span.offset))
    then Some_vt(ot_error(OtBounds(),span)) else ot_language_validate(b,span,info.features.count) end

implement ot_stage_plan(b,table,language,set) = let val info=ot_layout_info(table) in
  case+ validate_language(b,info,language) of
  | ~Some_vt(e) => PlanRejected(e)
  | ~None_vt() => selected(b,info,language,set) end
implement ot_stage_plan_requested(b,table,language,set) = let val info=ot_layout_info(table) in
  case+ validate_language(b,info,language) of
  | ~Some_vt(e) => PlanRejected(e)
  | ~None_vt() => requested(b,info,language,set) end
