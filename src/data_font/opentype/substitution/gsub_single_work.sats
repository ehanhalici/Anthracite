staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
(* A 16-bit glyph ID: the sum is taken modulo 65536. *)
fun gsub_delta_add(glyph: int,delta: int): [r:int | r >= 0; r <= 65535] int(r)
(* Over the indexed image: the stored coverage is bound to it once, its rows read as proven words. *)
fun gsub_delta_valid{n:nat}(b: !BufN(n),coverage: OtCoverageInfo,delta: int,glyphs: int): bool
fun gsub_array_valid{n,o,l,c:nat | o + l <= n; 6 + 2*c <= l}(b: !BufN(n),span: OtSpanAt(o,l),count: int(c),glyphs: int): bool
(* Internal query for a payload-validated flat descriptor retained by a cache. *)
fun gsub_single_query_info(b: !Buf,info: GsubSingleInfo,glyph: int): GsubSingleResult
(* The same over the indexed image. *)
fun gsub_single_query_info_in{n:nat}(b: !BufN(n),info: GsubSingleInfo,glyph: int): GsubSingleResult
