#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_mark_storage.sats"
(* The encoding is a two-valued flag word written only by encoding_code: 1 = ranges, 0 = list. *)
fun encoding_code(encoding: OtEncoding): int = case+ encoding of
  | OtList() => 0 | OtRanges() => 1
fun encoding_of(code: int): OtEncoding = if ieq(code, 1) then OtRanges() else OtList()

implement gdef_mark_descriptor_put(b,count,index,c) = let val at=5*index in
  bufn_set32(b,at,c.span.offset); bufn_set32(b,at+1,c.span.length);
  bufn_set32(b,at+2,encoding_code(c.encoding)); bufn_set32(b,at+3,c.count);
  bufn_set32(b,at+4,c.total) end

(* put wrote a coverage total (a natural); validated storage never reaches the logged zero. *)
fun total_checked(raw: int): [t:nat] int(t) = let val t=airlock_int(raw) in
  if t >= 0 then t else let val ()=println!("event=gdef_marks status=rejected reason=stored_total_negative") in 0 end end

implement gdef_mark_descriptor_get(b,count,index) = let val at=5*index
  val total=total_checked(bufn_get32(b,at+4)) in
  @{span= @{offset=bufn_get32(b,at),length=bufn_get32(b,at+1)},
    encoding=encoding_of(bufn_get32(b,at+2)),
    count=bufn_get32(b,at+3),total=total} end
