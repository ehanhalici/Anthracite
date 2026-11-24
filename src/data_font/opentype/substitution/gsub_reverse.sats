staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
fun gsub_reverse_parse(b: !Buf,span: OtSpan,glyphs: int): GsubReverseRead
fun gsub_reverse_parse_in{nb:nat}(b: !BufN(nb),span: OtSpan,glyphs: int): GsubReverseRead
(* Logical uint32 input with lookup-context filtering already applied. A run
   scheduler must visit candidates from end to start for lookup type 8. *)
fun gsub_reverse_match{c:nat}(b: !Buf,table: !GsubReverse,input: !BufN(c),count: int,start: int): GsubSingleResult
fun gsub_reverse_match_n{nb,c:nat}(b: !BufN(nb),table: !GsubReverse,input: !BufN(c),count: int,start: int): GsubSingleResult
fun gsub_reverse_dispose(table: GsubReverse): void
