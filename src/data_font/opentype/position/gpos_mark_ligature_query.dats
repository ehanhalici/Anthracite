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
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/opentype/position/gpos_mark_ligature_groups.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
fun missing(): GposMarkLigatureView =
  @{matched=false,mark=ot_anchor_missing(),target=ot_anchor_missing(),markClass=0,components=0}
(* The anchor row is start+component*classes+class: component and class are read from the font at
   query time, so the one run-time check is this row against the target cache; a miss is a visible no-match. *)
fun target_row{t:nat}(targets: !OtAnchorCache(t,t),row: [i:int] int(i)): Option_vt(OtAnchorSlot) =
  if row >= 0 then (if row < ot_anchor_cache_count(targets) then Some_vt(ot_anchor_cache_get(targets,row))
    else None_vt()) else None_vt()
fun slots {a,g,t,i,j:nat | i < a; j < g}(b: !Buf,info: GposMarkInfoOf(a,g),marks: !OtAnchorCache(a,a),groups: !GposLigatureGroups(g,g),
  targets: !OtAnchorCache(t,t),mark: int(i),target: int(j),component: int): GposMarkLigatureView = let
  val group=gpos_ligature_groups_get(groups,target)
in if ilt(component,0) orelse ige(component,group.components) then missing() else let
    val class=ot_u16(b,info.markArray,iadd(2,imul(mark,4)))
  in case+ target_row(targets,airlock_int(iadd(group.start,iadd(imul(component,info.classes),class)))) of
    | ~None_vt() => missing()
    | ~Some_vt(c) => let val found=case+ c.kind of | AnchorMissing() => false | AnchorPresent() => true
      in @{matched=found,mark=ot_anchor_cache_get(marks,mark),target=c,markClass=class,components=group.components} end end end
implement gpos_mark_ligature_query(b,table,mark,target,component) = let
  val+ GposMarkLigature(info,marks,groups,targets)=table
in case+ ot_coverage_slot(b,info.marks,mark) of
  | ~OtSlotMissing() => missing()
  | ~OtSlotAt(i) => case+ ot_coverage_slot(b,info.targets,target) of
    | ~OtSlotMissing() => missing()
    | ~OtSlotAt(j) => slots(b,info,marks,groups,targets,i,j,component) end
implement gpos_mark_ligature_dispose(table) = let val+ ~GposMarkLigature(info,marks,groups,targets)=table
  val ()=ot_anchor_cache_dispose(marks) and ()=ot_anchor_cache_dispose(targets)
in gpos_ligature_groups_dispose(groups) end
implement gpos_mark_ligature_glyphs(table) = let val+ GposMarkLigature(info,marks,groups,targets)=table in info.glyphs end
implement gpos_mark_ligature_components(b,table,target) = let
  val+ GposMarkLigature(info,marks,groups,targets)=table
in case+ ot_coverage_slot(b,info.targets,target) of
  | ~OtSlotMissing() => 0
  | ~OtSlotAt(j) => let val g=gpos_ligature_groups_get(groups,j) in g.components end end
