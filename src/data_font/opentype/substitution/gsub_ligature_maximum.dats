#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
(* A running maximum of component counts, always a natural number: each rule's u16 count
   replaces it only when strictly larger, which also rules out the ~1 read failure. *)
fun grown{m:nat}(maximum: int(m),value: int): [r:nat] int(r) = let val v=airlock_int(value)
in if v > maximum then v else maximum end
fun rules{n:nat}{m:nat} .<n>. (left: int(n),b: !Buf,s: OtSpan,i: int,maximum: int(m)): [r:nat] int(r) =
  if left = 0 then maximum else let val child=gsub_ligature_rule(b,s,i)
  in rules(left-1,b,s,iadd(i,1),grown(maximum,ot_u16(b,child.span,2))) end
(* The set count was validated by gsub_ligatures_validate before this runs, so the negative
   branch is a logged defensive stop that keeps the maximum found so far. *)
fun sets{n:nat}{m:nat} .<n>. (left: int(n),b: !Buf,info: GsubLigatureInfo,i: int,maximum: int(m)): [r:nat] int(r) =
  if left = 0 then maximum else let val child=gsub_ligature_set(b,info,i)
    val count=airlock_int(ot_u16(b,child.span,0))
  in if count < 0 then let val ()=println!("event=ligature_maximum status=rejected reason=negative_rule_count")
    in maximum end
    else sets(left-1,b,info,iadd(i,1),rules(count,b,child.span,0,maximum)) end
implement gsub_ligature_maximum(b,info) = case+ nat_ix(info.count) of
  | ~Some_vt(n) => sets(n,b,info,0,0)
  | ~None_vt() => let val ()=println!("event=ligature_maximum status=rejected reason=negative_count") in 0 end
