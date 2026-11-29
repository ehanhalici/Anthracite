staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"

(* The subtable bound to the image it is parsed from (m = the image's n). *)
fun gsub_single_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): GsubSingleBoundRead(nb)
(* The query of a bound subtable: every probe is a proven read of an image of n >= m bytes. No match leaves
   the input glyph unchanged, including out-of-domain queries. *)
fun gsub_single_query_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    info: GsubSingleInfoOf(m),
    glyph: int
): GsubSingleResult
fun gsub_single_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): GsubSingleRead
(* No match leaves the input glyph unchanged, including out-of-domain queries. A subtable bound to a
   longer image than the one read answers a logged miss: never a read outside it. *)
fun gsub_single_query(b: !Buf, table: !GsubSingle, glyph: int): GsubSingleResult
fun gsub_single_query_n{nb:nat}(b: !BufN(nb), table: !GsubSingle, glyph: int): GsubSingleResult
fun gsub_single_dispose(table: GsubSingle): void
