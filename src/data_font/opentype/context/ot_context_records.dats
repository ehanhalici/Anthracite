#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_work.sats"
fun bad_child(): OtChild = let
  val ()=println!("event=ot_context status=rejected reason=offset_outside_span") in
  @{kind=ChildInvalid(),span= @{offset=0,length=0}} end
(* The offset word of a set or rule lies inside its table once the table is bound; one outside it
   (never a validated table) is logged and the child is invalid. *)
implement ot_context_set(b,info,index) = let
  val w=ot_word16(b,info.span,iadd(info.setHeader,imul(index,2)))
in if w.ok then ot_optional_child(info.span,w.value,info.floor) else bad_child() end
implement ot_context_rule(b,set,index) = let
  val cw=ot_word16(b,set,0) val w=ot_word16(b,set,iadd(2,imul(index,2)))
in if not(cw.ok) then bad_child() else if not(w.ok) then bad_child()
  else ot_optional_child(set,w.value,iadd(2,imul(cw.value,2))) end
