staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_features_validate{n:nat}(b: !BufN(n), info: &OtLayoutInfo): Option_vt(OtError)
(* The same over the indexed image (a stored descriptor is bound to it once per call). *)
fun ot_feature_info{n:nat}(b: !BufN(n), span: OtSpan): OtFeatureInfo
fun ot_feature_at_in{n:nat}(b: !BufN(n), info: &OtLayoutInfo, index: natLte(65535)): OtFeatureInfo
