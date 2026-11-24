#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
implement ot_context_missing(domain) =
  @{domain=domain,matched=false,inputCount=0,actions= @{offset=0,length=0},actionCount=0,rule=0}
(* Hot path (per match): the count is narrowed by a test, no boxed Option_vt. *)
implement ot_context_result(domain,p,rule) = let val count=airlock_int(p.actionCount) in
  if count >= 0 then @{domain=domain,matched=true,inputCount=p.inputCount,
    actions= @{offset=iadd(p.span.offset,p.actionsAt),length=imul(p.actionCount,4)},actionCount=count,rule=rule}
  else let val ()=println!("event=context_result status=rejected reason=negative_action_count") in
    ot_context_missing(domain) end end
(* An action record lies inside the matched rule's span (validated); one outside it is logged and
   answers lookup ~1, which the caller rejects as outside the lookup list. *)
implement ot_context_action(b,result,index) = let
  val at=imul(index,4)
  val pw=ot_word16(b,result.actions,at) and lw=ot_word16(b,result.actions,iadd(at,2))
in if pw.ok then (if lw.ok then @{domain=result.domain,position=pw.value,lookup=lw.value}
    else let val ()=println!("event=context_action status=rejected reason=record_outside_span")
      in @{domain=result.domain,position=0,lookup=0-1} end)
  else let val ()=println!("event=context_action status=rejected reason=record_outside_span")
    in @{domain=result.domain,position=0,lookup=0-1} end end
implement ot_context_dispose(program) = let val+ ~OtContextProgram(info,domain,cache)=program in
  ot_cov_cache_dispose(cache) end
