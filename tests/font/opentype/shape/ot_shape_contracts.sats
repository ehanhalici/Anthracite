staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"

fun shape_test_fixture(required: int, last: string): Buf
fun shape_test_schedule(b: !Buf, m: !GlyphMetadata, required: int): [n:nat] OtShapeSchedule(1, n)
fun shape_test_masks(): OtShapeMasks
fun shape_test_request(): OtShapeRequest
fun shape_test_run(errors: &Nat >> _): GlyphRun(1)
fun shape_test_cases(): [ne:nat] int(ne)
fun shape_test_font(face: !SfntFace, db: !UnicodeDb, joining: !PropertyMap(3)): [ne:nat] int(ne)
fun shape_test_execution(): [ne:nat] int(ne)
