staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
fun ot_ligation_lookup_parse(b: !Buf,span: OtSpan,glyphs: int): OtLigationLookupRead
fun ot_ligation_lookup_parse_in{nb:nat}(b: !BufN(nb),span: OtSpan,glyphs: int): OtLigationLookupRead
fun ot_ligation_lookup_info(t: !OtLigationLookup): OtLookupInfo(1)
(* Glyph-domain size the lookup was validated against; always a natural number. *)
fun ot_ligation_lookup_glyphs(t: !OtLigationLookup): [n:nat] int(n)
(* Largest ligature component count over all subtables; always a natural number. *)
fun ot_ligation_lookup_maximum(t: !OtLigationLookup): [n:nat] int(n)
fun ot_ligation_lookup_dispose(t: OtLigationLookup): void
fun ot_ligation_lookup_query{c:nat}(b: !Buf,t: !OtLigationLookup,input: !BufN(c),count: int,start: int,remaining: &int >> _): GsubLigatureMatch
