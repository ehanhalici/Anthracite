fun gdef_test_metadata(): [ne:nat] int(ne)
fun gdef_test_marks(): [ne:nat] int(ne)
fun gdef_test_flags(): [ne:nat] int(ne)

staload "data_font/opentype/definition/gdef_types.sats"

fun gdef_test_font(path: string, base: int, mark: int, expected: GdefGlyphKind): [ne:nat] int(ne)
fun gdef_test_attach(): [ne:nat] int(ne)
