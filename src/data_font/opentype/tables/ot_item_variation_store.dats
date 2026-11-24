#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "foundation/int_kinds.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "data_font/opentype/tables/ot_item_variation.sats"

(* The subtable offsets lie inside the span (8 + 4*count <= length): each is a proven read. *)
fun validate_subtables {n,o,l,c,i:nat | o + l <= n; 8 + 4*c <= l; i <= c} .<c-i>. (
  b: !BufN(n), span: OtSpanAt(o,l), count: int(c), i: int(i)
): bool =
  if i >= count then true else let
    val off = ot_u32n(b, span, 8 + 4*i)
    val child = ot_child_n{n,o,l}(span, off, 8 + 4*count)
  in case+ child.kind of
    | ChildPresent() => if child.span.length >= 6
        then validate_subtables(b, span, count, i + 1) else false
    | ChildMissing() => false | ChildInvalid() => false end

fun check_region_bounds {n,o,l,c:nat | o + l <= n; 8 + 4*c <= l} (
  b: !BufN(n), span: OtSpanAt(o,l), rspan: OtSpan, axisCount: int, regionCount: int, count: int(c)
): OtItemVarStoreRead = let
  val needed = iadd(4, imul(regionCount, imul(axisCount, 6)))
in if ilt(rspan.length, needed) then ItemVarStoreRejected(ot_error(OtBounds(), span))
  else if not(validate_subtables(b, span, count, 0))
    then ItemVarStoreRejected(ot_error(OtBounds(), span))
  else let
    val rlist: OtVariationRegionList = @{span=rspan, axisCount=axisCount, regionCount=regionCount}
    val info: OtItemVarStoreInfo = @{span=span, regions=rlist, dataCount=count}
  in ItemVarStoreAccepted(info) end end

fun parse_store_regions {n,o,l,c:nat | o + l <= n; 8 + 4*c <= l} (
  b: !BufN(n), span: OtSpanAt(o,l), rlistChild: OtChildOf(n), count: int(c)
): OtItemVarStoreRead =
  case+ rlistChild.kind of
  | ChildPresent() => let
      val rspan = rlistChild.span
    in if rspan.length < 4 then ItemVarStoreRejected(ot_error(OtBounds(), span)) else let
      val axisCount = ot_u16n(b, rspan, 0)
      val regionCount = ot_u16n(b, rspan, 2)
    in check_region_bounds(b, span, rspan, axisCount, regionCount, count) end end
  | ChildMissing() => ItemVarStoreRejected(ot_error(OtBounds(), span)) | ChildInvalid() => ItemVarStoreRejected(ot_error(OtBounds(), span))

(* A present region list lies at or after the subtable offsets and before the end of the span,
   so a store whose offsets do not fit its span has no valid region list: OtBounds, as before. *)
implement ot_item_var_store_parse_n{n,o,l}(b, span) =
  if span.length < 8 then ItemVarStoreRejected(ot_error(OtBounds(), span))
  else if ot_u16n(b, span, 0) != 1 then ItemVarStoreRejected(ot_error(OtFormat(), span))
  else let
    val rlistOff = ot_u32n(b, span, 2)
    val count = ot_u16n(b, span, 6)
  in if 8 + 4*count > span.length then ItemVarStoreRejected(ot_error(OtBounds(), span))
    else let
      val rlist = ot_child_n{n,o,l}(span, rlistOff, 8 + 4*count)
    in parse_store_regions(b, span, rlist, count) end end

fun parse_bound {n:nat} (b: !BufN(n), span0: OtSpan): OtItemVarStoreRead = let val span = ot_span_lift(span0) in
  if ot_span_in(bufn_len(b), span) then ot_item_var_store_parse_n(b, span)
  else ItemVarStoreRejected(ot_error(OtBounds(), span0)) end
implement ot_item_var_store_parse(b, span) = let
  val () = buf_index_borrow(b)
  val r = parse_bound(b, span)
  val () = buf_unindex_borrow(b)
in r end

fun store_missing(): int = let
  val () = println!("event=item_var_store status=rejected reason=subtable_outside_store") in 0 end

fun store_delta_at {n,o,l:nat | o + l <= n} (
  b: !BufN(n), s: OtSpanAt(o,l), store: OtItemVarStoreInfo, outerIndex: int, innerIndex: int, coords: !Buf, axisCount: int
): FontUnitDelta = let
  val outer = airlock_int(outerIndex)
  val dc = airlock_int(store.dataCount)
in if outer < 0 then store_missing()
  else if dc < 0 then store_missing()
  else if 8 + 4*outer + 4 > s.length then store_missing()
  else let
    val off = ot_u32n(b, s, 8 + 4*outer)
    val child = ot_child_n{n,o,l}(s, off, 8 + 4*dc)
  in case+ child.kind of
    | ChildPresent() => ot_item_var_data_delta_n(b, child.span, store.regions, innerIndex, coords, axisCount)
    | ChildMissing() => 0 | ChildInvalid() => 0 end end

fun store_delta_bound {n:nat} (
  b: !BufN(n), store: OtItemVarStoreInfo, outerIndex: int, innerIndex: int, coords: !Buf, axisCount: int
): FontUnitDelta =
  if ilt(outerIndex, 0) orelse ige(outerIndex, store.dataCount) then 0 else let
    val s = ot_span_lift(store.span)
  in if ot_span_in(bufn_len(b), s) then store_delta_at(b, s, store, outerIndex, innerIndex, coords, axisCount)
    else store_missing() end

implement ot_item_var_store_delta_n(b, store, outerIndex, innerIndex, coords, axisCount) =
  store_delta_bound(b, store, outerIndex, innerIndex, coords, axisCount)
implement ot_item_var_store_delta(b, store, outerIndex, innerIndex, coords, axisCount) = let
  val () = buf_index_borrow(b)
  val r = store_delta_bound(b, store, outerIndex, innerIndex, coords, axisCount)
  val () = buf_unindex_borrow(b)
in r end

implement gdef_var_store_parse(b, h) = case+ h.variations.kind of
  | ChildPresent() => ot_item_var_store_parse(b, h.variations.span)
  | ChildMissing() => ItemVarStoreRejected(ot_error(OtBounds(), h.span)) | ChildInvalid() => ItemVarStoreRejected(ot_error(OtBounds(), h.span))

implement gdef_var_store_delta(b, h, outerIndex, innerIndex, coords, axisCount) =
  case+ gdef_var_store_parse(b, h) of
  | ~ItemVarStoreAccepted(store) => ot_item_var_store_delta(b, store, outerIndex, innerIndex, coords, axisCount)
  | ~ItemVarStoreRejected(_) => 0
