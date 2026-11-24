#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"
fun accepted{a,g:nat}(b: !Buf,root: OtSpan,marks: OtCoverageInfoOf(a),targets: OtCoverageInfoOf(g),
  mark: OtSpan,target: OtSpan,glyphs: Nat): GposMarkHeaderRead = let
  val mw=ot_word16(b,mark,0) and tw=ot_word16(b,target,0) and cw=ot_word16(b,root,6)
  val m=mw.value and t=tw.value and classes=cw.value
in if not(mw.ok) then MarkHeaderRejected(ot_error(OtBounds(),mark))
  else if not(tw.ok) then MarkHeaderRejected(ot_error(OtBounds(),target))
  else if not(cw.ok) then MarkHeaderRejected(ot_error(OtBounds(),root))
  else if ine(m,marks.total) orelse ine(t,targets.total) then MarkHeaderRejected(ot_error(OtCoverageIndex(),root))
  else if not(ot_rows_fit(mark,2,m,4)) then MarkHeaderRejected(ot_error(OtBounds(),mark))
  else if not(gpos_mark_records(b,mark,m,classes)) then MarkHeaderRejected(ot_error(OtReference(),mark))
  else if not(ot_anchor_cache_capacity(m)) then MarkHeaderRejected(ot_error(OtCapacity(),mark))
  else MarkHeaderAccepted(@{marks=marks,targets=targets,markArray=mark,targetArray=target,
    classes=classes,markCount=m,targetCount=t,glyphs=glyphs}) end
fun target{a,g:nat}(b: !Buf,s: OtSpan,m: OtCoverageInfoOf(a),t: OtCoverageInfoOf(g),mark: OtSpan,glyphs: Nat): GposMarkHeaderRead = let
  val w=ot_word16(b,s,10)
  val child=ot_optional_child(s,w.value,12)
in if not(w.ok) then MarkHeaderRejected(ot_error(OtBounds(),s)) else case+ child.kind of
  | ChildMissing() => MarkHeaderRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => MarkHeaderRejected(ot_error(OtBounds(),s))
  | ChildPresent() => if ilt(child.span.length,2) then MarkHeaderRejected(ot_error(OtBounds(),child.span))
    else accepted(b,s,m,t,mark,child.span,glyphs) end
implement gpos_mark_arrays(b,s,m,t,glyphs) = let val w=ot_word16(b,s,8) val child=ot_optional_child(s,w.value,12) in
  if not(w.ok) then MarkHeaderRejected(ot_error(OtBounds(),s)) else case+ child.kind of
  | ChildMissing() => MarkHeaderRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => MarkHeaderRejected(ot_error(OtBounds(),s))
  | ChildPresent() => if ilt(child.span.length,2) then MarkHeaderRejected(ot_error(OtBounds(),child.span))
    else target(b,s,m,t,child.span,glyphs) end
