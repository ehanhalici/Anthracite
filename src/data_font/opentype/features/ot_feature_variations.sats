staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"

(* The header of a span: one comparison binds it to the image, then every read is proven. *)
fun ot_feature_variations_parse{n:nat}(b: !BufN(n), span: OtSpan):<1> OtFeatureVariationsRead

(* Over the image while the layout table is parsed: every read a proven index. *)
fun ot_feature_variations_validate_n{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)

(* The same over the indexed image: a span proven inside it is read with every offset proven. *)
fun ot_condition_eval_n{n,o,l,k:nat | o + l <= n; n <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    coords: !BufN(k),
    axisCount: natLte(65535)
):<1> bool

fun ot_condition_set_eval_n{n,k:nat | n <= SZ_MAX}(
    b: !BufN(n),
    child: OtChildOf(n),
    coords: !BufN(k),
    axisCount: natLte(65535)
):<1> OtConditionVerdict

fun ot_feature_table_subst_find_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    substSpan: OtSpanAt(o, l),
    featureIndex: natLte(65535)
):<1> OtChildOf(n)
