#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
(* A negative total marks a rejected table: every count below was read as u16/u32 from the
   font, and a negative one is logged and stops the sum instead of counting as zero. *)
fun rules{n:nat} .<n>. (left: int(n),b: !Buf,s: OtSpan,i: int,total: llint): llint =
  if left = 0 then total else let val child=gsub_ligature_rule(b,s,i)
  in rules(left-1,b,s,iadd(i,1),total+g0int2int_int_llint(iadd(ot_u16(b,child.span,2),1))) end
fun rejected(): llint = let
  val ()=println!("event=ligation_cost status=rejected reason=negative_count") in ~1LL end
fun sets{n:nat} .<n>. (left: int(n),b: !Buf,info: GsubLigatureInfo,i: int,total: llint): llint =
  if left = 0 then total else let val child=gsub_ligature_set(b,info,i)
    val count=airlock_int(ot_u16(b,child.span,0))
  in if count < 0 then rejected() else let
    val value=rules(count,b,child.span,0,total+g0int2int_int_llint(iadd(count,1)))
  in sets(left-1,b,info,iadd(i,1),value) end end
(* The ligature payload validated the set count; the None case is a defensive visible reject. *)
implement ot_ligation_charge(b,info,remaining) = let
  val floor=g0int2int_int_llint(iadd(info.count,info.coverage.count))+1024LL
  val cost=(case+ nat_ix(info.count) of
    | ~Some_vt(n) => sets(n,b,info,0,floor) | ~None_vt() => rejected())
in if cost < g0int2int_int_llint(0) then false else if cost > g0int2int_int_llint(remaining) then false else let
  val ()=remaining := isub(remaining,airlock_i32(cost))
in true end end
