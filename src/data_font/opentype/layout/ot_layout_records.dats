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
fun list_unbound(): int = let
  val ()=println!("event=ot_records status=rejected reason=list_outside_image") in 0 end
implement ot_record_list_in(b,s0,header) = let
  val s=ot_span_lift(s0) val h=airlock_int(header)
in if not(ot_span_in(bufn_len(b),s)) then @{span=s0,header=header,count=list_unbound()}
  else if h < 2 then @{span=s0,header=header,count=list_unbound()}
  else if h > s.length then @{span=s0,header=header,count=list_unbound()}
  else @{span=s0,header=header,count=ot_u16n(b,s,h-2)} end
implement ot_record_list(b,s,header) = let
  val () = buf_index_borrow(b)
  val r = ot_record_list_in(b,s,header)
  val () = buf_unindex_borrow(b)
in r end

fun bad_tag(): OtTag = let
  val ()=println!("event=ot_records status=rejected reason=row_outside_image") in @{code=0} end
(* The list bound to the image: its span inside it and its rows inside its span. *)
fun record_tag_bound {n:nat} (b: !BufN(n),r: OtRecordList,index: int): OtTag = let
  val s=ot_span_lift(r.span) val h=airlock_int(r.header) val i=airlock_int(index)
in if not(ot_span_in(bufn_len(b),s)) then bad_tag()
  else if h < 0 then bad_tag()
  else if i < 0 then bad_tag()
  else if i > 65535 then bad_tag()
  else if h + 6*i + 4 > s.length then bad_tag()
  else ot_tag_at_n(b,s,h+6*i) end
implement ot_record_tag_in(b,r,index) = record_tag_bound(b,r,index)
implement ot_record_tag(b,r,index) = let
  val () = buf_index_borrow(b)
  val t = record_tag_bound(b,r,index)
  val () = buf_unindex_borrow(b)
in t end

fun child_unbound(): OtChild = let
  val ()=println!("event=ot_records status=rejected reason=row_outside_image") in
  @{kind=ChildInvalid(),span= @{offset=0,length=0}} end
fun record_child_bound {n:nat} (b: !BufN(n),r: OtRecordList,index: int): OtChild = let
  val s=ot_span_lift(r.span) val h=airlock_int(r.header) val i=airlock_int(index)
  val c=airlock_int(r.count)
in if not(ot_span_in(bufn_len(b),s)) then child_unbound()
  else if h < 0 then child_unbound()
  else if i < 0 then child_unbound()
  else if c < 0 then child_unbound()
  else if i > 65535 then child_unbound()
  else if h + 6*i + 6 > s.length then child_unbound()
  else ot_optional_child(r.span,ot_u16n(b,s,h+6*i+4),iadd(r.header,imul(r.count,6))) end
implement ot_record_child_in(b,r,index) = record_child_bound(b,r,index)
implement ot_record_child(b,r,index) = let
  val () = buf_index_borrow(b)
  val c = record_child_bound(b,r,index)
  val () = buf_unindex_borrow(b)
in c end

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

(* Binary search over the rows [lo, hi) of a list whose rows lie inside its span. *)
fun find_n {n,o,l,h,c,lo,hi:nat | o + l <= n; h + 6*c <= l; lo <= hi; hi <= c} .<hi-lo>.
  (b: !BufN(n),r: OtRecordsAt(o,l,h,c),tag: OtTag,lo: int(lo),hi: int(hi)): OtIndex =
  if lo >= hi then @{found=false,index=0} else let
    val mid=ot_midpoint(lo,hi)
    val value=ot_record_tag_n(b,r,mid)
  in if ilt(tag.code,value.code) then find_n(b,r,tag,lo,mid)
    else if igt(tag.code,value.code) then find_n(b,r,tag,mid+1,hi)
    else @{found=true,index=mid} end

(* A list that does not bind (never a validated one) is logged and finds nothing. *)
fun find_bound {n:nat} (b: !BufN(n),r: OtRecordList,tag: OtTag): OtIndex = let
  val s=ot_span_lift(r.span) val h=airlock_int(r.header) val c=airlock_int(r.count)
  fun unbound(): OtIndex = let
    val ()=println! ("event=ot_record_find status=rejected reason=list_outside_image")
  in @{found=false,index=0} end
in if not(ot_span_in(bufn_len(b),s)) then unbound()
  else if h < 0 then unbound()
  else if c < 0 then unbound()
  else if h + 6*c > s.length then unbound()
  else find_n(b,@{span=s,header=h,count=c},tag,0,c) end
implement ot_record_find_in(b,r,tag) = find_bound(b,r,tag)
implement ot_record_find(b,r,tag) = let
  val () = buf_index_borrow(b)
  val i = find_bound(b,r,tag)
  val () = buf_unindex_borrow(b)
in i end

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
