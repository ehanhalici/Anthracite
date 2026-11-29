staload "mem.sats"
staload "data_font/opentype/position/gpos_value_types.sats"

fun gpos_test_formats(): [ne:nat] int(ne)
fun gpos_test_values(): [ne:nat] int(ne)
fun gpos_test_anchors(): [ne:nat] int(ne)
fun gpos_test_errors(): [ne:nat] int(ne)
fun gpos_fixture_value(format: OtValueFormat): Buf
