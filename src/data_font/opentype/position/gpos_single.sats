staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
fun gpos_single_parse(b: !Buf,span: OtSpan,glyphs: int): GposSingleRead
fun gpos_single_parse_in{nb:nat}(b: !BufN(nb),span: OtSpan,glyphs: int): GposSingleRead
fun gpos_single_parse_n{n,o,l:nat | o + l <= n}(b: !BufN(n),span: OtSpanAt(o,l),glyphs: int): GposSingleRead
fun gpos_single_query(b: !Buf,table: !GposSingle,glyph: int): GposSingleView
fun gpos_single_query_n{nb:nat}(b: !BufN(nb),table: !GposSingle,glyph: int): GposSingleView
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_single_glyphs(table: !GposSingle): [n:nat] int(n)
fun gpos_single_dispose(table: GposSingle): void
