staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ligature_fixture(): Buf
fun ligature_test_priority(): [ne:nat] int(ne)
fun ligature_test_errors(): [ne:nat] int(ne)
fun ligature_test_stress(): [ne:nat] int(ne)

datatype LigatureTestFont =
      LigatureLatin
    | LigatureArabic

fun ligature_test_font(path: string, font: LigatureTestFont): [ne:nat] int(ne)
