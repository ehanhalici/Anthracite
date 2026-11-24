staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
fun ot_coverage_parse(b: !Buf,span: OtSpan,glyphs: int): OtCoverageRead
fun ot_coverage_index(b: !Buf,coverage: OtCoverageInfo,glyph: int): OtIndex
fun ot_coverage_slot{t:nat}(b: !Buf,coverage: OtCoverageInfoOf(t),glyph: int): OtSlotOf(t)
(* The same over the indexed image: a span proven inside it is parsed with no read check;
   a stored descriptor is bound to the image once per query (span and rows inside). *)
fun ot_coverage_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n),span: OtSpanAt(o,l),glyphs: int): OtCoverageRead
fun ot_coverage_index_n{n:nat}(b: !BufN(n),coverage: OtCoverageInfo,glyph: int): OtIndex
fun ot_coverage_slot_n{n:nat}{t:nat}(b: !BufN(n),coverage: OtCoverageInfoOf(t),glyph: int): OtSlotOf(t)
