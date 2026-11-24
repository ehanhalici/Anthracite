#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

fun axis_coord(coords: !Buf, axis: int, count: int): int =
  if ilt(axis, count) then let
    val at_0 = imul(axis, 2)
    val at_8 = iadd(8, imul(axis, 2))
  in if ige(buf_len(coords), iadd(at_8, 2)) andalso ieq(buf_len(coords), iadd(8, imul(count, 2)))
    then sfnt_signed16(coords, at_8)
    else if ige(buf_len(coords), iadd(at_0, 2)) then sfnt_signed16(coords, at_0)
    else 0 end
  else 0

implement ot_condition_eval_n(b, span, coords, axisCount) =
  if span.length < 8 then false else let
    val fmt = ot_u16n(b, span, 0)
    val axis = ot_u16n(b, span, 2)
    val minVal = ot_s16n(b, span, 4)
    val maxVal = ot_s16n(b, span, 6)
    val c = axis_coord(coords, axis, axisCount)
  in ieq(fmt, 1) andalso ile(minVal, maxVal) andalso ige(c, minVal) andalso ile(c, maxVal) end

(* The offsets lie inside the span (2 + 4*count <= length): each is a proven read. *)
fun all_conditions {n,o,l,c,m,i:nat | o + l <= n; 2 + 4*c <= l; i + m == c} .<m>. (
  m: int(m), b: !BufN(n), span: OtSpanAt(o,l), count: int(c), coords: !Buf, axisCount: int, i: int(i)
): bool =
  if m = 0 then true else let
    val off = ot_u32n(b, span, 2 + 4*i)
    val child = ot_child_n{n,o,l}(span, off, 2 + 4*count)
  in case+ child.kind of
    | ChildPresent() => if ot_condition_eval_n(b, child.span, coords, axisCount)
        then all_conditions(m - 1, b, span, count, coords, axisCount, i + 1) else false
    | ChildMissing() => false | ChildInvalid() => false end

implement ot_condition_set_eval_n(b, child, coords, axisCount) = case+ child.kind of
  | ChildMissing() => true
  | ChildInvalid() => false
  | ChildPresent() => let
      val span = child.span
    in if span.length < 2 then false else let
      val count = ot_u16n(b, span, 0)
    in if span.length < 2 + 4*count then false
      else all_conditions(count, b, span, count, coords, axisCount, 0) end end

fun eval_bound {n:nat} (b: !BufN(n), span0: OtSpan, coords: !Buf, axisCount: int): bool = let val span = ot_span_lift(span0) in
  if ot_span_in(bufn_len(b), span) then ot_condition_eval_n(b, span, coords, axisCount) else false end
implement ot_condition_eval(b, span, coords, axisCount) = let
  val () = buf_index_borrow(b)
  val r = eval_bound(b, span, coords, axisCount)
  val () = buf_unindex_borrow(b)
in r end

fun set_bound {n:nat} (b: !BufN(n), child: OtChild, coords: !Buf, axisCount: int): bool = let
  val span = ot_span_lift(child.span)
in case+ child.kind of
  | ChildMissing() => true
  | ChildInvalid() => false
  | ChildPresent() => if ot_span_in(bufn_len(b), span)
      then ot_condition_set_eval_n(b, @{kind=ChildPresent(), span=span}, coords, axisCount) else false end
implement ot_condition_set_eval(b, child, coords, axisCount) = let
  val () = buf_index_borrow(b)
  val r = set_bound(b, child, coords, axisCount)
  val () = buf_unindex_borrow(b)
in r end
