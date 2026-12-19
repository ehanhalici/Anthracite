staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_features_validate{n:nat}(b: !BufN(n), info: &OtLayoutInfo):<1> Option_vt(OtError)
(* The feature of a list inside the first m bytes of the image, read with an image of nb >= m bytes: the
   feature table is inside the image, so it is read with no bind. *)
fun ot_feature_at_in{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    features: OtRecordHeadOf(m),
    index: natLte(65535)
):<1> OtFeatureInfoOf(m)
