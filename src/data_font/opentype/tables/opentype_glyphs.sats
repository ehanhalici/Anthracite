staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
(* An already bounded uint16 array, header is a byte offset, not a mode. *)
fun ot_glyph_array_valid(b: !Buf,span: OtSpan,header: int,count: int,glyphs: int): bool
(* The same over the indexed image: the rows are proven inside the span. *)
fun ot_glyph_array_valid_n{n,o,l,h,c:nat | o + l <= n; h + 2*c <= l}(b: !BufN(n),span: OtSpanAt(o,l),header: int(h),count: int(c),glyphs: int): bool
