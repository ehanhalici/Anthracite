staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ot_fixture_words(words: string): Buf
fun ot_fixture_span(b: !Buf): OtSpan
(* The bytes of src after its 8 byte header appended to dst (nothing for a src shorter than the header). *)
fun ot_fixture_append_tail(dst: &Buf >> Buf, src: !Buf): void
fun ot_fixture_put16(b: !Buf, relative: int, value: int): void
fun ot_fixture_read16(b: !Buf, relative: int): [r:int | r >= ~1; r <= 65535] int(r)
(* A fixture value as a glyph id; one outside 0..65535 becomes 65535, which no fixture run holds (a failing
   expectation, as the run rejected it before glyph ids were typed). *)
fun ot_fixture_glyph(value: int): natLte(65535)
(* A word of a lookup subtable the fixture walks; outside the span it reads 0 (a failing expectation). *)
fun ot_fixture_word16(b: !Buf, span: OtSpan, at: int): natLte(65535)
fun ot_fixture_reject_coverage(b: !Buf, span: OtSpan, glyphs: int): [r:nat | r <= 1] int(r)
fun ot_fixture_reject_class(b: !Buf, span: OtSpan, glyphs: int): [r:nat | r <= 1] int(r)
fun ot_fixture_reject_device(b: !Buf, span: OtSpan): [r:nat | r <= 1] int(r)
