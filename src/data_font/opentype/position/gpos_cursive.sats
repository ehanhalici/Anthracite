staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
fun gpos_cursive_parse(b: !Buf,span: OtSpan,glyphs: int): GposCursiveRead
fun gpos_cursive_parse_in{nb:nat}(b: !BufN(nb),span: OtSpan,glyphs: int): GposCursiveRead
fun gpos_cursive_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n),span: OtSpanAt(o,l),glyphs: int): GposCursiveRead
fun gpos_cursive_query(b: !Buf,table: !GposCursive,glyph: int): GposCursiveView
fun gpos_cursive_pair(b: !Buf,table: !GposCursive,first: int,second: int): GposCursivePair
fun gpos_cursive_query_n{nb:nat}(b: !BufN(nb),table: !GposCursive,glyph: int): GposCursiveView
fun gpos_cursive_pair_n{nb:nat}(b: !BufN(nb),table: !GposCursive,first: int,second: int): GposCursivePair
fun gpos_cursive_dispose(table: GposCursive): void
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_cursive_glyphs(table: !GposCursive): [n:nat] int(n)
