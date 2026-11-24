staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
fun gpos_pair_parse(b: !Buf,span: OtSpan,glyphs: int): GposPairRead
fun gpos_pair_parse_in{nb:nat}(b: !BufN(nb),span: OtSpan,glyphs: int): GposPairRead
fun gpos_pair_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n),span: OtSpanAt(o,l),glyphs: int): GposPairRead
(* Logical glyph order. Lookup filtering and the next-candidate scheduler are
   the caller's job; progress distinguishes absent from present-zero value2. *)
fun gpos_pair_query(b: !Buf,table: !GposPairs,first: int,second: int): GposPairView
fun gpos_pair_query_n{nb:nat}(b: !BufN(nb),table: !GposPairs,first: int,second: int): GposPairView
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_pair_glyphs(table: !GposPairs): [n:nat] int(n)
fun gpos_pair_dispose(table: GposPairs): void
