#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"

fun next_index {w:nat}{f,i:nat | i < f} (
  work: !BidiWorkOf(w), i: int(i), finish: int(f)): [j:int | i < j; j <= f] int(j) =
  if not(bidi_class_is_isolate(bidi_original(work,i))) then i + 1 else let
    val matching = airlock_int(bidi_match(work,i))
  in if matching < 0 then finish else if matching >= finish then finish
    else if matching <= i then i + 1 else matching + 1 end

fun strong_index {w:nat}{f,i:nat | i <= f} .<f-i>. (
  finish: int(f), work: !BidiWorkOf(w), i: int(i)): [j:int | i <= j; j <= f] int(j) =
  if i >= finish then i
  else if bidi_class_is_strong(bidi_original(work,i)) then i
  else strong_index(finish,work,next_index(work,i,finish))

fun strong_level {w:nat}(work: !BidiWorkOf(w), start: int, finish: int, fallback: int): int = let
  val f = airlock_nat(imax(0,finish))
  val s = airlock_nat(imax(0,start))
in if s >= f then fallback else let
    val at = strong_index(f,work,s)
  in if at >= f then fallback else
    if bidi_class_is_ltr(bidi_original(work,at)) then 0 else 1 end end

implement bidi_paragraph_level(work,direction) = case+ direction of
  | ForceLtr() => 0 | ForceRtl() => 1
  | AutoLtr() => strong_level(work,0,bidi_count(work),0)
  | AutoRtl() => strong_level(work,0,bidi_count(work),1)

implement bidi_first_strong_level(work,start,finish) = strong_level(work,start,finish,0)
