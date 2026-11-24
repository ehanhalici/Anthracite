staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
fun ot_cov_cache_parse_child(b: !Buf,child: OtChild,glyphs: int,remaining: &int >> _): OtCoverageRead
(* The same over the indexed image: the child is bound to it once, and its coverage count is a proven read. *)
fun ot_cov_cache_parse_child_in{n:nat}(b: !BufN(n),child: OtChild,glyphs: int,remaining: &int >> _): OtCoverageRead
