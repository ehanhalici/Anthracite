#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "data_text/utf8/utf8.sats"
fun byte_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1),limit: int,offset: int,relative: int): int =
  if ilt(relative,isub(limit,offset)) then doc_byte(d,iadd(offset,relative)) else 0
fun next{nD1,tD1:nat}(d: !DocOf(nD1, tD1),offset: int,limit: int): int = let
  val window: Utf8Window= @{available=imin(4,isub(limit,offset)),first=doc_byte(d,offset),
    second=byte_at(d,limit,offset,1),third=byte_at(d,limit,offset,2),fourth=byte_at(d,limit,offset,3)}
  val step=utf8_window_step(window,offset)
in step.next end
(* Each step consumes at least one byte, so the bytes left (limit - start) bound
   the steps; a step that did not move (never produced for start < limit) just
   ends the walk where it stands. *)
fun advance{nD1,tD1:nat}{left:nat} .<left>. (left: int(left),d: !DocOf(nD1, tD1),start: int,limit: int,count: int): int =
  if ige(start,limit) orelse ile(count,0) then start else if left = 0 then start
  else advance(left-1,d,next(d,start,limit),limit,isub(count,1))
fun count{nD1,tD1:nat}{left:nat} .<left>. (left: int(left),d: !DocOf(nD1, tD1),start: int,limit: int,total: int): int =
  if ige(start,limit) then total else if left = 0 then total
  else count(left-1,d,next(d,start,limit),limit,iadd(total,1))
implement doc_advance_cps(d,start,limit,n) = advance(airlock_nat(imax(0,isub(limit,start))),d,start,limit,n)
implement doc_codepoints(d,start,limit) = count(airlock_nat(imax(0,isub(limit,start))),d,start,limit,0)
