#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/tables/opentype_device.sats"
implement ot_adjustment_absent() = @{kind=AdjustmentAbsent(),
  device= @{span= @{offset=0,length=0},packing=OtBits2(),first=0,last=0},outer=0,inner=0}
fun child{n,o,l:nat | o + l <= n}(b: !BufN(n),s: OtSpanAt(o,l)): OtAdjustmentRead = case+ ot_device_parse_n(b,s) of
  | ~DeviceRejected(e) => AdjustmentRejected(e)
  | ~DeviceAccepted(d) => AdjustmentAccepted(@{kind=AdjustmentDevice(),device=d,outer=0,inner=0})
  | ~DeviceVariation(outer,inner) => let val none=ot_adjustment_absent() in
      AdjustmentAccepted(@{kind=AdjustmentVariation(),device=none.device,outer=outer,inner=inner}) end
implement ot_adjustment_parse_n{n,o,l}(b,parent,offset,floor) =
  if ilt(floor,0) orelse igt(floor,parent.length)
    then AdjustmentRejected(ot_error(OtBounds(),parent)) else let
    val target=ot_child_dyn{n,o,l}(parent,offset,floor)
  in case+ target.kind of
    | ChildMissing() => AdjustmentAccepted(ot_adjustment_absent())
    | ChildInvalid() => AdjustmentRejected(ot_error(OtBounds(),parent))
    | ChildPresent() => child(b,target.span) end
fun parse_bound{n:nat}(b: !BufN(n),p0: OtSpan,offset: int,floor: int): OtAdjustmentRead = let
  val p=ot_span_lift(p0)
in if ot_span_in(bufn_len(b),p) then ot_adjustment_parse_n(b,p,offset,floor)
  else AdjustmentRejected(ot_error(OtBounds(),p0)) end
implement ot_adjustment_parse(b,parent,offset,floor) = let
  val () = buf_index_borrow(b)
  val r = parse_bound(b,parent,offset,floor)
  val () = buf_unindex_borrow(b)
in r end
