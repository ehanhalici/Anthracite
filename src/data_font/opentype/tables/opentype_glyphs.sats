staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* Every glyph id of the rows is below the glyph count; the rows are proven inside the span, the span
   inside the image. *)
fun ot_glyph_array_valid_n{n,o,l,h,c:nat | o + l <= n; h + 2 * c <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    header: int(h),
    count: int(c),
    glyphs: OtGlyphCount
):<1> bool
