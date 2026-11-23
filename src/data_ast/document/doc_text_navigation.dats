#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "data_text/utf8/utf8.sats"
(* The walks below stay inside [0, l) with l <= t (the text length): a limit past
   the end of the text is the end of the text. *)
fun byte_at{n,t:nat}{o,l:nat | o < l; l <= t}(d: !DocOf(n, t), l: int(l), offset: int(o), relative: int): int =
  if ilt(relative,isub(l,offset)) then (
    case+ text_ix(l, iadd(offset,relative)) of
    | ~Some_vt(p) => doc_byte_at(d, p)
    | ~None_vt() => 0
  ) else 0
fun next{n,t:nat}{o,l:nat | o < l; l <= t}(d: !DocOf(n, t),offset: int(o),l: int(l)): int = let
  val window: Utf8Window= @{available=imin(4,isub(l,offset)),first=doc_byte_at(d,offset),
    second=byte_at(d,l,offset,1),third=byte_at(d,l,offset,2),fourth=byte_at(d,l,offset,3)}
  val step=utf8_window_step(window,offset)
in step.next end
(* Each step consumes at least one byte, so the bytes left (l - start) bound
   the steps; a step that did not move (never produced for start < l) just
   ends the walk where it stands. *)
fun advance{n,t:nat}{l:nat | l <= t}{left:nat} .<left>. (left: int(left),d: !DocOf(n, t),l: int(l),start: int,count: int): int =
  if ile(count,0) then start else if left = 0 then start
  else (
    case+ text_ix(l, start) of
    | ~None_vt() => start
    | ~Some_vt(p) => advance(left-1,d,l,next(d,p,l),isub(count,1))
  )
fun count{n,t:nat}{l:nat | l <= t}{left:nat} .<left>. (left: int(left),d: !DocOf(n, t),l: int(l),start: int,total: int): int =
  if left = 0 then total
  else (
    case+ text_ix(l, start) of
    | ~None_vt() => total
    | ~Some_vt(p) => count(left-1,d,l,next(d,p,l),iadd(total,1))
  )
implement doc_advance_cps(d,start,limit,n) = let
  val t = doc_text_len(d)
  val [l:int] l = airlock_int(limit)
in
  if l < 0 then start
  else if l > t then advance(airlock_nat(imax(0,isub(t,start))),d,t,start,n)
  else advance(airlock_nat(imax(0,isub(l,start))),d,l,start,n)
end
implement doc_codepoints(d,start,limit) = let
  val t = doc_text_len(d)
  val [l:int] l = airlock_int(limit)
in
  if l < 0 then 0
  else if l > t then count(airlock_nat(imax(0,isub(t,start))),d,t,start,0)
  else count(airlock_nat(imax(0,isub(l,start))),d,l,start,0)
end
