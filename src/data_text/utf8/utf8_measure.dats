#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"
(* invariant: utf8_step advances at least one byte below the limit *)
fun decode_exhausted(): int = anth_die_int()
implement utf8_unit(step,offset) = case+ step.kind of
  | Utf8End() => @{cp=decode_exhausted(),next=offset,errors=0}
  | Utf8Scalar() => @{cp=step.value,next=step.next,errors=0}
  | Utf8Malformed() => @{cp=UNICODE_REPLACEMENT_SCALAR,next=step.next,errors=1}
implement utf8_unit_of{o}{m}(step) =
  if step.whole then @{cp=step.value,next=step.next,errors=0}
  else @{cp=UNICODE_REPLACEMENT_SCALAR,next=step.next,errors=1}

(* Every step advances past the offset and stays within the length: l - o is the metric. *)
fun measure {l,o:nat | o <= l} .<l-o>. (
  length: int(l),source: !Buf,offset: int(o),count: int,errors: int
): Utf8Measure =
  if offset >= length then @{count=count,errors=errors} else let
    val item=utf8_unit_of{o}{l}(utf8_advance(source,length,offset))
  in measure(length,source,item.next,iadd(count,1),iadd(errors,item.errors)) end
implement utf8_measure(source,length) = measure(airlock_nat(imax(0,length)),source,0,0,0)
