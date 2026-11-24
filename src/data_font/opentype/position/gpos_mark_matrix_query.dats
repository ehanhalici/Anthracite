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
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
fun missing(): GposMarkMatrixView = @{matched=false,mark=ot_anchor_missing(),target=ot_anchor_missing(),markClass=0}
(* The target row is (target*classes+class): target and class are read from the font at query time,
   so the one run-time check is this row against the target cache; a miss is a visible no-match. *)
fun target_row{t:nat}(targets: !OtAnchorCache(t,t),row: [i:int] int(i)): Option_vt(OtAnchorSlot) =
  if row >= 0 then (if row < ot_anchor_cache_count(targets) then Some_vt(ot_anchor_cache_get(targets,row))
    else None_vt()) else None_vt()
fun class_unbound(): GposMarkMatrixView = let
  val ()=println!("event=gpos_mark_matrix status=rejected reason=mark_record_outside_image") in missing() end
(* The mark's record lies inside the mark array (validated at the parse); the array is bound to the
   image once per query, a record outside it is a logged no-match. *)
fun slots{a,g,t,i:nat | i < a}{nb:nat}(b: !BufN(nb),info: GposMarkInfoOf(a,g),marks: !OtAnchorCache(a,a),
  targets: !OtAnchorCache(t,t),mark: int(i),target: int): GposMarkMatrixView = let
  val ms=ot_span_lift(info.markArray)
in if not(ot_span_in(bufn_len(b),ms)) then class_unbound() else let
  val w=ot_u16_row(b,ms,2+4*mark)
in if not(w.ok) then class_unbound() else let val class=w.value in
 case+ target_row(targets,airlock_int(iadd(imul(target,info.classes),class))) of
  | ~None_vt() => missing()
  | ~Some_vt(c) => let val found=case+ c.kind of | AnchorMissing() => false | AnchorPresent() => true
    in @{matched=found,mark=ot_anchor_cache_get(marks,mark),target=c,markClass=class} end end end end
fun query_in{nb:nat}{kind:int}(b: !BufN(nb),table: !GposMarkMatrix(kind),mark: int,target: int): GposMarkMatrixView = let
  val+ GposMarkMatrix(domain,info,marks,targets)=table
  val t=ot_coverage_index_n(b,info.targets,target)
in if not(t.found) then missing() else case+ ot_coverage_slot_n(b,info.marks,mark) of
  | ~OtSlotMissing() => missing()
  | ~OtSlotAt(i) => slots(b,info,marks,targets,i,t.index) end
implement gpos_mark_matrix_query(b,table,mark,target) = let
  val () = buf_index_borrow(b)
  val r = query_in(b,table,mark,target)
  val () = buf_unindex_borrow(b)
in r end
implement gpos_mark_matrix_dispose(table) = let val+ ~GposMarkMatrix(domain,info,marks,targets)=table
  val ()=ot_anchor_cache_dispose(marks)
in ot_anchor_cache_dispose(targets) end
implement gpos_mark_matrix_glyphs(table) = let val+ GposMarkMatrix(domain,info,marks,targets)=table in info.glyphs end
implement gpos_mark_matrix_target(b,table,glyph) = let
  val+ GposMarkMatrix(domain,info,marks,targets)=table
  val index=ot_coverage_index(b,info.targets,glyph)
in index.found end
