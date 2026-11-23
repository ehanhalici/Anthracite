staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
(* A 16-bit glyph ID: the sum is taken modulo 65536. *)
fun gsub_delta_add(glyph: int,delta: int): [r:int | r >= 0; r <= 65535] int(r)
fun gsub_delta_valid(b: !Buf,coverage: OtCoverageInfo,delta: int,glyphs: int): bool
fun gsub_array_valid(b: !Buf,span: OtSpan,count: int,glyphs: int): bool
(* Internal query for a payload-validated flat descriptor retained by a cache. *)
fun gsub_single_query_info(b: !Buf,info: GsubSingleInfo,glyph: int): GsubSingleResult
