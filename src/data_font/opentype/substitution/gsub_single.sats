staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
fun gsub_single_parse(b: !Buf,span: OtSpan,glyphs: int): GsubSingleRead
fun gsub_single_parse_in{nb:nat}(b: !BufN(nb),span: OtSpan,glyphs: int): GsubSingleRead
(* No match leaves the input glyph unchanged, including out-of-domain queries. *)
fun gsub_single_query(b: !Buf,table: !GsubSingle,glyph: int): GsubSingleResult
fun gsub_single_query_n{nb:nat}(b: !BufN(nb),table: !GsubSingle,glyph: int): GsubSingleResult
fun gsub_single_dispose(table: GsubSingle): void
