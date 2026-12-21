staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* An already bounded uint16 array, header is a byte offset, not a mode. *)
fun ot_glyph_array_valid{h,c:int}(
    b: !Buf,
    span: OtSpan,
    header: int(h),
    count: int(c),
    glyphs: OtGlyphCount
):<1> bool
(* A span already bound to the image, a header and count a parse computed: the rows are checked once
   against the span (a negative or outside run is invalid, visibly) and then read as proven. *)
fun ot_glyph_array_valid_in{n,o,l:nat | o + l <= n}{h,c:int}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    header: int(h),
    count: int(c),
    glyphs: OtGlyphCount
):<1> bool
(* The same over the indexed image: the rows are proven inside the span. *)
fun ot_glyph_array_valid_n{n,o,l,h,c:nat | o + l <= n; h + 2 * c <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    header: int(h),
    count: int(c),
    glyphs: OtGlyphCount
):<1> bool
