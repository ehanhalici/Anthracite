staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"

fun sequence_fixture(): Buf
fun sequence_test_formats(): [ne:nat] int(ne)
fun sequence_test_errors(): [ne:nat] int(ne)
fun sequence_test_stress(): [ne:nat] int(ne)
fun sequence_test_extension(): [ne:nat] int(ne)
fun sequence_test_fonts(path: string): [ne:nat] int(ne)
