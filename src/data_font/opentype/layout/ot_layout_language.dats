#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
implement ot_language_info(b,s) = let val required=ot_u16(b,s,2) in
  @{span=s,count=ot_u16(b,s,4),
    required= @{found=ine(required,WORD16_MAX_VALUE),index=if ine(required,WORD16_MAX_VALUE) then required else 0}} end

(* The feature indices lie inside the span (6 + 2*count <= length): each is a proven read. *)
fun indices_valid {n,o,l,c,i:nat | o + l <= n; 6 + 2*c <= l; i <= c} .<c-i>.
  (b: !BufN(n),s: OtSpanAt(o,l),count: int(c),i: int(i),features: int): bool =
  if i >= count then true else if ige(ot_u16n(b,s,6+2*i),features) then false
    else indices_valid(b,s,count,i+1,features)

implement ot_language_work_n(b,s,features,remaining) =
  if s.length < 6 then Some_vt(ot_error(OtBounds(),s))
  else if ot_u16n(b,s,0) != 0 then Some_vt(ot_error(OtFormat(),s)) else let
    val required=ot_u16n(b,s,2) and count=ot_u16n(b,s,4)
  in if 6 + 2*count > s.length then Some_vt(ot_error(OtBounds(),s))
    else if not(ot_layout_charge(remaining,count+1)) then Some_vt(ot_error(OtCapacity(),s))
    else if required != WORD16_MAX_VALUE andalso ige(required,features) then Some_vt(ot_error(OtReference(),s))
    else if not(indices_valid(b,s,count,0,features)) then Some_vt(ot_error(OtReference(),s))
    else None_vt() end

fun work_bound {n:nat} (b: !BufN(n),s0: OtSpan,features: int,remaining: &int >> _): Option_vt(OtError) = let
  val s=ot_span_lift(s0)
in if ot_span_in(bufn_len(b),s) then ot_language_work_n(b,s,features,remaining)
  else Some_vt(ot_error(OtBounds(),s0)) end
implement ot_language_work(b,s,features,remaining) = let
  val () = buf_index_borrow(b)
  val r = work_bound(b,s,features,remaining)
  val () = buf_unindex_borrow(b)
in r end

implement ot_language_validate(b,s,features) = let var remaining: int=OT_WORK_BUDGET in
  ot_language_work(b,s,features,remaining) end
