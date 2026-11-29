staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"

fun single_expect(b: !Buf, s: OtSpan, glyphs: int, input: int, output: int): [r:nat | r <= 1] int(r)
fun single_reject(b: !Buf, s: OtSpan, glyphs: int): [r:nat | r <= 1] int(r)
fun single_test_formats(): [ne:nat] int(ne)
fun single_test_mutations(): [ne:nat] int(ne)
fun single_test_stress(): [ne:nat] int(ne)

datatype SingleTestFont =
      SingleLatin
    | SingleArabic

fun single_test_font(path: string, font: SingleTestFont): [ne:nat] int(ne)
fun single_font_oracle(font: SingleTestFont): Buf
