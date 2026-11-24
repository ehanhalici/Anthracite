staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"

fun ot_feature_variations_parse(
  b: !Buf, span: OtSpan
): OtFeatureVariationsRead

(* Over the image while the layout table is parsed: every read a proven index. *)
fun ot_feature_variations_validate_n{n:nat}(
  b: !BufN(n), info: OtLayoutInfoOf(n), remaining: &int >> _
): Option_vt(OtError)

(* The same over the indexed image: a span proven inside it is read with every offset proven. *)
fun ot_condition_eval_n{n,o,l:nat | o + l <= n}(
  b: !BufN(n), span: OtSpanAt(o,l), coords: !Buf, axisCount: int
): bool

fun ot_condition_set_eval_n{n:nat}(
  b: !BufN(n), child: OtChildOf(n), coords: !Buf, axisCount: int
): bool

fun ot_feature_table_subst_find_n{n,o,l:nat | o + l <= n}(
  b: !BufN(n), substSpan: OtSpanAt(o,l), featureIndex: int
): OtChildOf(n)

fun ot_condition_eval(
  b: !Buf, span: OtSpan, coords: !Buf, axisCount: int
): bool

fun ot_condition_set_eval(
  b: !Buf, child: OtChild, coords: !Buf, axisCount: int
): bool

fun ot_feature_variations_active_subst(
  b: !Buf, vinfo: OtFeatureVariationsInfo, coords: !Buf, axisCount: int
): OtChild

fun ot_feature_table_subst_find(
  b: !Buf, substSpan: OtSpan, featureIndex: int
): OtChild

fun ot_feature_at_with_variations(
  b: !Buf, info: OtLayoutInfo, featureIndex: int, coords: !Buf, axisCount: int
): OtFeatureInfo
