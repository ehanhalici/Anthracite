#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"

fun class_fallback(): [r:int | r >= 0; r <= 65535] int(r) = let
  val () = println!("event=classdef status=rejected reason=unvalidated_class_value")
in 0 end
(* Validated tables never reach class_fallback: the parse bounds every row value to a uint16. *)
fun class_checked(v: int): [r:int | r >= 0; r <= 65535] int(r) = let val x=airlock_int(v) in
  if x >= 0 then (if x <= 65535 then x else class_fallback()) else class_fallback() end

fun range_value {fuel:nat} .<fuel>. (fuel: int(fuel),b: !Buf,s: OtSpan,
  gid: int,lo: int,hi: int): [r:int | r >= 0; r <= 65535] int(r) =
  if ige(lo,hi) then 0 else if fuel = 0 then 0 else let
    val mid=iadd(lo,idiv(isub(hi,lo),2))
    val row=ot_range(b,s,mid)
  in if ilt(gid,row.first) then range_value(fuel-1,b,s,gid,lo,mid)
    else if igt(gid,row.last) then range_value(fuel-1,b,s,gid,iadd(mid,1),hi)
    else class_checked(row.value) end

fun list_value(b: !Buf,c: OtClassInfo,gid: int): [r:int | r >= 0; r <= 65535] int(r) =
  if ilt(gid,c.first) orelse ige(isub(gid,c.first),c.count) then 0
  else class_checked(ot_u16(b,c.span,iadd(6,imul(isub(gid,c.first),2))))

implement ot_classdef_value(b,c,gid) = case+ c.encoding of
  | OtList() => list_value(b,c,gid)
  | OtRanges() => let (* a validated count is a uint16 and never negative; the logged 0 is defensive *)
    val n=airlock_int(c.count) in
    if n >= 0 then range_value(n+1,b,c.span,gid,0,n)
    else let val () = println!("event=classdef status=rejected reason=negative_count") in 0 end end
