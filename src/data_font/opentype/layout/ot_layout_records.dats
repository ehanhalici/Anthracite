#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_records.sats"
implement ot_record_list(b,s,header) =
  @{span=s,header=header,count=ot_u16(b,s,isub(header,2))}
implement ot_record_tag(b,r,index) = ot_tag_at(b,r.span,iadd(r.header,imul(index,6)))
implement ot_record_child(b,r,index) = ot_optional_child(r.span,
  ot_u16(b,r.span,iadd(iadd(r.header,imul(index,6)),4)),iadd(r.header,imul(r.count,6)))

fun ordered {n:nat} .<n>. (n: int(n),b: !Buf,r: OtRecordList,i: int,previous: int): bool =
  if n = 0 then true else let
    val tag=ot_record_tag(b,r,i)
    val child=ot_record_child(b,r,i)
  in if not(ot_tag_valid(tag.code)) orelse ilt(tag.code,previous) then false else
    case+ child.kind of
    | ChildMissing() => false | ChildInvalid() => false
    | ChildPresent() => ordered(n-1,b,r,iadd(i,1),tag.code) end

fun distinct {n:nat} .<n>. (n: int(n),b: !Buf,r: OtRecordList,i: int,previous: int): bool =
  if n = 0 then true else let val tag=ot_record_tag(b,r,i) in
    if ile(tag.code,previous) then false else distinct(n-1,b,r,iadd(i,1),tag.code) end

implement ot_records_repeated(b,r) = let val n=airlock_int(r.count) in
  if n < 0 then let val ()=println! ("event=ot_records status=rejected reason=negative_count") in false end
  else ot_rows_fit(r.span,r.header,n,6) andalso ordered(n,b,r,0,~1) end
implement ot_records_unique(b,r) = let val n=airlock_int(r.count) in
  if n < 0 then let val ()=println! ("event=ot_records status=rejected reason=negative_count") in false end
  else ot_records_repeated(b,r) andalso distinct(n,b,r,0,~1) end

fun find {fuel:nat} .<fuel>. (fuel: int(fuel),b: !Buf,r: OtRecordList,tag: OtTag,lo: int,hi: int): int =
  if ige(lo,hi) then ~1 else if fuel = 0 then ~1 else let
    val mid=iadd(lo,idiv(isub(hi,lo),2))
    val value=ot_record_tag(b,r,mid)
  in if ilt(tag.code,value.code) then find(fuel-1,b,r,tag,lo,mid)
    else if igt(tag.code,value.code) then find(fuel-1,b,r,tag,iadd(mid,1),hi) else mid end
(* A negative record count is not a table that was ever validated: not found, logged. *)
implement ot_record_find(b,r,tag) = let val fuel=airlock_int(iadd(r.count,1)) in
  if fuel < 1 then let val ()=println! ("event=ot_record_find status=rejected reason=negative_count")
    in @{found=false,index=0} end
  else let val index=find(fuel,b,r,tag,0,r.count) in
    @{found=ige(index,0),index=if ige(index,0) then index else 0} end end

(* ---- proven reads of a fitting record list (the parse) ---- *)
implement ot_record_head_n{n,o,l,h}(b,s,header) = let
  val at: int(h-2) = header-2
  val count=ot_u16n(b,s,at)
in @{span=s,header=header,count=count} end
implement ot_records_fit(r) = r.header + 6*r.count <= r.span.length
implement ot_record_tag_n(b,r,index) = ot_tag_at_n(b,r.span,r.header+6*index)
implement ot_record_child_n{n,o,l,h,c,i}(b,r,index) =
  ot_child_n{n,o,l}(r.span,ot_u16n(b,r.span,r.header+6*index+4),r.header+6*r.count)

fun ordered_n {n,o,l,h,c,i:nat | o + l <= n; h + 6*c <= l; i <= c} .<c-i>.
  (b: !BufN(n),r: OtRecordsAt(o,l,h,c),i: int(i),previous: int): bool =
  if i >= r.count then true else let
    val tag=ot_record_tag_n(b,r,i)
    val child=ot_record_child_n(b,r,i)
  in if not(ot_tag_valid(tag.code)) orelse ilt(tag.code,previous) then false else
    case+ child.kind of
    | ChildMissing() => false | ChildInvalid() => false
    | ChildPresent() => ordered_n(b,r,i+1,tag.code) end

fun distinct_n {n,o,l,h,c,i:nat | o + l <= n; h + 6*c <= l; i <= c} .<c-i>.
  (b: !BufN(n),r: OtRecordsAt(o,l,h,c),i: int(i),previous: int): bool =
  if i >= r.count then true else let val tag=ot_record_tag_n(b,r,i) in
    if ile(tag.code,previous) then false else distinct_n(b,r,i+1,tag.code) end

implement ot_records_repeated_n(b,r) = ordered_n(b,r,0,~1)
implement ot_records_unique_n(b,r) = ordered_n(b,r,0,~1) andalso distinct_n(b,r,0,~1)
