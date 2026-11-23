#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_features.sats"
staload "data_font/opentype/layout/ot_layout_records.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_feature_set.sats"
staload "data_font/opentype/layout/ot_layout_plan_work.sats"

(* A selected feature index comes from the font (checked against the feature count by
   ot_language_validate); it is parsed once more here into a proven flag offset, and a
   violation answers false so the selection is rejected. *)
fun select {n,f,c:nat | f <= c} .<n>. (n: int(n),b: !Buf,info: OtLayoutInfo,l: OtLanguageInfo,
  set: !OtFeatureSet,flags: !BufN(c),features: int(f),i: int): bool =
  if n = 0 then true else let
    val raw=ot_u16(b,l.span,iadd(6,imul(i,2)))
    val tag=ot_record_tag(b,info.features,raw)
    val index=airlock_int(raw)
  in if ot_feature_set_contains(set,tag) then (if index >= 0 then (if index < features
      then let val ()=bufn_set(flags,index,1) in select(n-1,b,info,l,set,flags,features,iadd(i,1)) end
      else false) else false)
    else select(n-1,b,info,l,set,flags,features,iadd(i,1)) end

(* One flag byte per feature; one spare byte keeps an empty table allocated. *)
fun flag_store {f:nat}(f: int(f)): [c:nat | f <= c] BufN(c) =
  if f = 0 then bufn_make(1) else bufn_make(f)

fun selected_flags{f:nat}(b: !Buf,info: OtLayoutInfo,language: OtChild,set: !OtFeatureSet,f: int(f)): OtFeatureSelectionRead = let
  val [c:int] flags=flag_store(f)
  val ok: bool=case+ language.kind of
    | ChildMissing() => true | ChildInvalid() => true
    | ChildPresent() => let val l=ot_language_info(b,language.span) val n=airlock_int(l.count) in
      if n >= 0 then select(n,b,info,l,set,flags,f,0)
      else let val ()=println! ("event=ot_plan_selection status=rejected reason=negative_feature_count") in false end end
in if ok then SelectionAccepted(OtFeatureSelection(flags,f)) else let val ()=bufn_free(flags) in SelectionRejected() end end
implement ot_plan_selection_requested(b,info,language,set) = let val f=airlock_int(info.features.count) in
  if f >= 0 then selected_flags(b,info,language,set,f)
  else let val ()=println! ("event=ot_plan_selection status=rejected reason=negative_feature_table_count") in SelectionRejected() end end
fun require {f,c:nat | f <= c}(b: !Buf,language: OtChild,flags: !BufN(c),f: int(f)): bool =
  case+ language.kind of
  | ChildMissing() => true | ChildInvalid() => true
  | ChildPresent() => let val l=ot_language_info(b,language.span) in
    if l.required.found then let val index=airlock_int(l.required.index) in
      if index >= 0 then (if index < f then let val ()=bufn_set(flags,index,1) in true end else false) else false end
    else true end
implement ot_plan_selection(b,info,language,set) =
  case+ ot_plan_selection_requested(b,info,language,set) of
  | ~SelectionRejected() => SelectionRejected()
  | ~SelectionAccepted(selected) => let
    val+ OtFeatureSelection(flags,f)=selected
    val ok=require(b,language,flags,f)
  in if ok then SelectionAccepted(selected) else let val ()=ot_plan_selection_dispose(selected) in SelectionRejected() end end
implement ot_plan_selection_dispose(selected) = let val+ ~OtFeatureSelection(flags,f)=selected in bufn_free(flags) end

(* Feature i < f holds from the invariant i + n = f. ~1: over the work budget. *)
fun cost {n,f,i,c:nat | i+n == f; f <= c} .<n>. (n: int(n),b: !Buf,info: OtLayoutInfo,flags: !BufN(c),all: int(f),i: int(i),total: int): int =
  if n = 0 then total else let
    val extra=if ieq(bufn_get(flags,i),0) then 0 else let val f=ot_feature_at(b,info,i) in iadd(f.count,1) end
  in if igt(extra,isub(OT_WORK_BUDGET,total)) then ~1
    else cost(n-1,b,info,flags,all,i+1,iadd(total,extra)) end
implement ot_plan_reference_cost(b,info,selected) = let val+ OtFeatureSelection(flags,f)=selected
  val total=airlock_int(cost(f,b,info,flags,f,0,0))
in if total >= 0 then total else ~1 end
