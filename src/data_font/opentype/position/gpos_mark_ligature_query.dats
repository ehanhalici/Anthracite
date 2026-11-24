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
fun class_unbound(): GposMarkLigatureView = let
  val ()=println!("event=gpos_mark_ligature status=rejected reason=mark_record_outside_image") in missing() end
(* The mark's record lies inside the mark array (validated at the parse); the array is bound to the
   image once per query, a record outside it is a logged no-match. *)
fun slots {a,g,t,i,j:nat | i < a; j < g}{nb:nat}(b: !BufN(nb),info: GposMarkInfoOf(a,g),marks: !OtAnchorCache(a,a),groups: !GposLigatureGroups(g,g),
  targets: !OtAnchorCache(t,t),mark: int(i),target: int(j),component: int): GposMarkLigatureView = let
  val group=gpos_ligature_groups_get(groups,target)
  val ms=ot_span_lift(info.markArray)
in if ilt(component,0) orelse ige(component,group.components) then missing()
  else if not(ot_span_in(bufn_len(b),ms)) then class_unbound() else let
    val w=ot_u16_row(b,ms,2+4*mark)
  in if not(w.ok) then class_unbound() else let val class=w.value in case+ target_row(targets,airlock_int(iadd(group.start,iadd(imul(component,info.classes),class)))) of
    | ~None_vt() => missing()
    | ~Some_vt(c) => let val found=case+ c.kind of | AnchorMissing() => false | AnchorPresent() => true
      in @{matched=found,mark=ot_anchor_cache_get(marks,mark),target=c,markClass=class,components=group.components} end end end end
fun query_in{nb:nat}(b: !BufN(nb),table: !GposMarkLigature,mark: int,target: int,component: int): GposMarkLigatureView = let
  val+ GposMarkLigature(info,marks,groups,targets)=table
in case+ ot_coverage_slot_n(b,info.marks,mark) of
  | ~OtSlotMissing() => missing()
  | ~OtSlotAt(i) => case+ ot_coverage_slot_n(b,info.targets,target) of
    | ~OtSlotMissing() => missing()
    | ~OtSlotAt(j) => slots(b,info,marks,groups,targets,i,j,component) end
implement gpos_mark_ligature_query(b,table,mark,target,component) = let
  val () = buf_index_borrow(b)
  val r = query_in(b,table,mark,target,component)
  val () = buf_unindex_borrow(b)
in r end
implement gpos_mark_ligature_dispose(table) = let val+ ~GposMarkLigature(info,marks,groups,targets)=table
  val ()=ot_anchor_cache_dispose(marks) and ()=ot_anchor_cache_dispose(targets)
in gpos_ligature_groups_dispose(groups) end
implement gpos_mark_ligature_glyphs(table) = let val+ GposMarkLigature(info,marks,groups,targets)=table in info.glyphs end
implement gpos_mark_ligature_components(b,table,target) = let
  val+ GposMarkLigature(info,marks,groups,targets)=table
in case+ ot_coverage_slot(b,info.targets,target) of
  | ~OtSlotMissing() => 0
  | ~OtSlotAt(j) => let val g=gpos_ligature_groups_get(groups,j) in g.components end end
