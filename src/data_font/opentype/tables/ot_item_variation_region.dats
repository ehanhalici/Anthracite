#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/checked_ix.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "data_font/opentype/tables/ot_item_variation.sats"

fun axis_scalar(start: int, peak: int, finish: int, c: int): int =
  if ilt(start, ~32768) orelse ilt(peak, ~32768) orelse ilt(finish, ~32768) then 0
  else if igt(start, peak) orelse igt(peak, finish) then 0
  else if ieq(peak, 0) then WORD16_MODULUS
  else if ilt(c, start) orelse igt(c, finish) then 0
  else if ieq(c, peak) then WORD16_MODULUS
  else if ilt(c, peak) then
    (if ieq(peak, start) then 0
     else let
       val num = g0int2int_int_llint(isub(c, start)) * 65536LL
       val den = g0int2int_int_llint(isub(peak, start))
     in airlock_i32(num / den) end)
  else
    (if ieq(finish, peak) then 0
     else let
       val num = g0int2int_int_llint(isub(finish, c)) * 65536LL
       val den = g0int2int_int_llint(isub(finish, peak))
     in airlock_i32(num / den) end)

fun axis_coord(coords: !Buf, axis: int, count: int): int =
  if ilt(axis, count) then let
    val at_0 = imul(axis, 2)
    val at_8 = iadd(8, imul(axis, 2))
  in if ige(buf_len(coords), iadd(at_8, 2)) andalso ieq(buf_len(coords), iadd(8, imul(count, 2)))
    then sfnt_signed16(coords, at_8)
    else if ige(buf_len(coords), iadd(at_0, 2)) then sfnt_signed16(coords, at_0)
    else 0 end
  else 0

(* The axes of the region lie inside the span (at + 6*axes <= length): each coordinate is a proven read. *)
fun region_scalar_axes {n,o,l,at,a,i:nat | o + l <= n; at + 6*a <= l; i <= a} .<a-i>. (
  b: !BufN(n), s: OtSpanAt(o,l), coords: !Buf, axisCount: int, at: int(at), axes: int(a), acc: int, i: int(i)
): int =
  if i >= axes then acc else if ieq(acc, 0) then 0 else let
    val start = ot_s16n(b, s, at + 6*i)
    val peak = ot_s16n(b, s, at + 6*i + 2)
    val finish = ot_s16n(b, s, at + 6*i + 4)
    val c = axis_coord(coords, i, axisCount)
    val sc = axis_scalar(start, peak, finish, c)
    val prod = g0int2int_int_llint(acc) * g0int2int_int_llint(sc)
    val nextAcc = airlock_i32(prod / 65536LL)
  in region_scalar_axes(b, s, coords, axisCount, at, axes, nextAcc, i + 1) end

(* A region outside its list or outside the image is logged and contributes 0, never read. *)
fun region_missing(): int = let
  val () = println!("event=item_var_region status=rejected reason=region_outside_list") in 0 end

fun region_scalar_raw {n:nat} (b: !BufN(n), regions: OtVariationRegionList, regionIndex: int, coords: !Buf, axisCount: int): int =
  if ilt(regionIndex, 0) orelse ige(regionIndex, regions.regionCount) then 0
  else let
    val s = ot_span_lift(regions.span)
    val axes = airlock_int(regions.axisCount)
    val at = airlock_int(iadd(4, imul(regionIndex, imul(regions.axisCount, 6))))
  in if not(ot_span_in(bufn_len(b), s)) then region_missing()
    else if axes < 0 then region_missing()
    else if at < 0 then region_missing()
    else if at + 6*axes > s.length then region_missing()
    else region_scalar_axes(b, s, coords, axisCount, at, axes, WORD16_MODULUS, 0) end

implement ot_item_var_region_scalar_n(b, regions, regionIndex, coords, axisCount) =
  checked_upto("ot_item_var_region_scalar", region_scalar_raw(b, regions, regionIndex, coords, axisCount), 65536)
implement ot_item_var_region_scalar(b, regions, regionIndex, coords, axisCount) = let
  val () = buf_index_borrow(b)
  val r = ot_item_var_region_scalar_n(b, regions, regionIndex, coords, axisCount)
  val () = buf_unindex_borrow(b)
in r end
