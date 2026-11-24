staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
fun ot_feature_info(b: !Buf,span: OtSpan): OtFeatureInfo
fun ot_features_validate(b: !Buf,info: OtLayoutInfo): Option_vt(OtError)
fun ot_feature_at(b: !Buf,info: OtLayoutInfo,index: int): OtFeatureInfo
(* The same over the indexed image (a stored descriptor is bound to it once per call). *)
fun ot_feature_info_in{n:nat}(b: !BufN(n),span: OtSpan): OtFeatureInfo
fun ot_feature_at_in{n:nat}(b: !BufN(n),info: OtLayoutInfo,index: int): OtFeatureInfo
