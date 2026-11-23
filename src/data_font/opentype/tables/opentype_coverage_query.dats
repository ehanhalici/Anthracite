#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

fun list_index {fuel:nat} .<fuel>. (fuel: int(fuel),b: !Buf,s: OtSpan,
  gid: int,lo: int,hi: int): int =
  if ige(lo,hi) then ~1 else if fuel = 0 then ~1 else let
    val mid=iadd(lo,idiv(isub(hi,lo),2))
    val value=ot_u16(b,s,iadd(4,imul(mid,2)))
  in if ilt(gid,value) then list_index(fuel-1,b,s,gid,lo,mid)
    else if igt(gid,value) then list_index(fuel-1,b,s,gid,iadd(mid,1),hi)
    else mid end

fun range_index {fuel:nat} .<fuel>. (fuel: int(fuel),b: !Buf,s: OtSpan,
  gid: int,lo: int,hi: int): int =
  if ige(lo,hi) then ~1 else if fuel = 0 then ~1 else let
    val mid=iadd(lo,idiv(isub(hi,lo),2))
    val row=ot_range(b,s,mid)
  in if ilt(gid,row.first) then range_index(fuel-1,b,s,gid,lo,mid)
    else if igt(gid,row.last) then range_index(fuel-1,b,s,gid,iadd(mid,1),hi)
    else iadd(row.value,isub(gid,row.first)) end

(* A validated count is a uint16 and never negative; the logged miss is defensive and never
   reached by a validated coverage. *)
fun index_of(b: !Buf,c: OtCoverageInfo,gid: int): int = let val n=airlock_int(c.count) in
  if n < 0 then let val () = println!("event=coverage status=rejected reason=negative_count") in ~1 end
  else case+ c.encoding of
  | OtList() => list_index(n+1,b,c.span,gid,0,n)
  | OtRanges() => range_index(n+1,b,c.span,gid,0,n) end

implement ot_coverage_index(b,c,gid) = let val index=index_of(b,c,gid) in
  @{found=ige(index,0),index=if ige(index,0) then index else 0} end
(* The slot is below the total by the parse: a list slot is a probe below the count, a range slot
   is the validated running total. A slot outside it is answered as a miss, never indexed. *)
implement ot_coverage_slot(b,c,gid) = let val index=airlock_int(index_of(b,c,gid)) in
  if index >= 0 then (if index < c.total then OtSlotAt(index) else OtSlotMissing()) else OtSlotMissing() end
