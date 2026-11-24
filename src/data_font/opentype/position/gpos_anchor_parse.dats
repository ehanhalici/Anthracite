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
staload "data_font/opentype/position/gpos_value_work.sats"
(* Every word read is one comparison inside the span; the parse rejects with OtBounds when a word is not. *)
fun accepted(b: !Buf,s: OtSpan,kind: OtAnchorKind,point: int,dx: OtAdjustment,dy: OtAdjustment): OtAnchorRead = let
  val x=ot_word16(b,s,2) and y=ot_word16(b,s,4)
in if not(x.ok) then AnchorRejected(ot_error(OtBounds(),s))
  else if not(y.ok) then AnchorRejected(ot_error(OtBounds(),s))
  else AnchorAccepted(@{kind=kind,x=ot_value_signed16(x.value),y=ot_value_signed16(y.value),
    point=point,dx=dx,dy=dy}) end
fun y_device(b: !Buf,s: OtSpan,dx: OtAdjustment): OtAnchorRead = let val w=ot_word16(b,s,8) in
  if not(w.ok) then AnchorRejected(ot_error(OtBounds(),s)) else
  case+ ot_adjustment_parse(b,s,w.value,10) of
  | ~AdjustmentRejected(e) => AnchorRejected(e)
  | ~AdjustmentAccepted(dy) => accepted(b,s,AnchorDevices(),0,dx,dy) end
fun devices(b: !Buf,s: OtSpan): OtAnchorRead =
  if ilt(s.length,10) then AnchorRejected(ot_error(OtBounds(),s)) else let val w=ot_word16(b,s,6) in
    if not(w.ok) then AnchorRejected(ot_error(OtBounds(),s)) else
    case+ ot_adjustment_parse(b,s,w.value,10) of
    | ~AdjustmentRejected(e) => AnchorRejected(e) | ~AdjustmentAccepted(dx) => y_device(b,s,dx) end
fun format_of(b: !Buf,s: OtSpan): OtAnchorRead = let val a=ot_adjustment_absent() val fmt=ot_word16(b,s,0) in
  if not(fmt.ok) then AnchorRejected(ot_error(OtBounds(),s)) else
  case+ fmt.value of
  | 1 => accepted(b,s,AnchorCoordinates(),0,a,a)
  | 2 => if ilt(s.length,8) then AnchorRejected(ot_error(OtBounds(),s)) else let val point=ot_word16(b,s,6) in
      if not(point.ok) then AnchorRejected(ot_error(OtBounds(),s))
      else accepted(b,s,AnchorContour(),point.value,a,a) end
  | 3 => devices(b,s) | _ => AnchorRejected(ot_error(OtFormat(),s)) end
implement ot_anchor_parse(b,s) =
  if not(ot_span_valid(b,s)) orelse ilt(s.length,6) then AnchorRejected(ot_error(OtBounds(),s))
  else format_of(b,s)
