staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "foundation/int_kinds.sats"

(* The deltas below are signed sums of 16-bit table deltas weighted by region scalars, rounded: FontUnitDelta (a signed
   difference whose range follows the font file and cannot be proven; the scalar is a 16.16 weight in 0..65536). *)

fun ot_item_var_store_parse(
  b: !Buf, span: OtSpan
): OtItemVarStoreRead

(* The same over the indexed image: a span proven inside it is parsed with every read proven; a
   stored descriptor (regions, store, data span) is bound to the image once per query. *)
fun ot_item_var_store_parse_n{n,o,l:nat | o + l <= n}(
  b: !BufN(n), span: OtSpanAt(o,l)
): OtItemVarStoreRead

fun ot_item_var_region_scalar_n{n:nat}(
  b: !BufN(n), regions: OtVariationRegionList, regionIndex: int, coords: !Buf, axisCount: int
): [s:nat | s <= 65536] int(s)

fun ot_item_var_store_delta_n{n:nat}(
  b: !BufN(n), store: OtItemVarStoreInfo, outerIndex: int, innerIndex: int, coords: !Buf, axisCount: int
): FontUnitDelta

fun ot_item_var_data_delta_n{n,o,l:nat | o + l <= n}(
  b: !BufN(n), s: OtSpanAt(o,l), regions: OtVariationRegionList, inner: int, coords: !Buf, axisCount: int
): FontUnitDelta

fun ot_item_var_region_scalar(
  b: !Buf, regions: OtVariationRegionList, regionIndex: int, coords: !Buf, axisCount: int
): [s:nat | s <= 65536] int(s)

fun ot_item_var_store_delta(
  b: !Buf, store: OtItemVarStoreInfo, outerIndex: int, innerIndex: int, coords: !Buf, axisCount: int
): FontUnitDelta

fun ot_item_var_data_delta(
  b: !Buf, s: OtSpan, regions: OtVariationRegionList, inner: int, coords: !Buf, axisCount: int
): FontUnitDelta

fun gdef_var_store_parse(
  b: !Buf, h: GdefHeaderInfo
): OtItemVarStoreRead

fun gdef_var_store_delta(
  b: !Buf, h: GdefHeaderInfo, outerIndex: int, innerIndex: int, coords: !Buf, axisCount: int
): FontUnitDelta
