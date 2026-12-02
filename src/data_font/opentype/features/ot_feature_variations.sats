staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"

(* The header of a span: one comparison binds it to the image, then every read is proven. *)
fun ot_feature_variations_parse{n:nat}(b: !BufN(n), span: OtSpan): OtFeatureVariationsRead

(* Over the image while the layout table is parsed: every read a proven index. *)
fun ot_feature_variations_validate_n{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    remaining: &int >> _
): Option_vt(OtError)

(* The same over the indexed image: a span proven inside it is read with every offset proven. *)
fun ot_condition_eval_n{n,o,l,k:nat | o + l <= n; n <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    coords: !BufN(k),
    axisCount: int
): bool

fun ot_condition_set_eval_n{n,k:nat | n <= SZ_MAX}(
    b: !BufN(n),
    child: OtChildOf(n),
    coords: !BufN(k),
    axisCount: int
): OtConditionVerdict

fun ot_feature_table_subst_find_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    substSpan: OtSpanAt(o, l),
    featureIndex: int
): OtChildOf(n)

(* The first record whose condition set holds over the coordinates; a stored descriptor is
   bound to the image once per query. *)
fun ot_feature_variations_active_subst{n,k:nat}(
    b: !BufN(n),
    vinfo: OtFeatureVariationsInfo,
    coords: !BufN(k),
    axisCount: int
): OtChild
