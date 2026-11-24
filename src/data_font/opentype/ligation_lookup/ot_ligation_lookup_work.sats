staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
fun ot_ligation_tables_make{n:nat}(n: int(n)): OtLigationTables(n,0)
fun ot_ligation_tables_append{n,i:nat | i < n}(t: OtLigationTables(n,i),info: GsubLigatureInfo): OtLigationTables(n,i+1)
fun ot_ligation_tables_get{n,i,k:nat | k < i; i <= n}(t: !OtLigationTables(n,i),index: int(k)): GsubLigatureInfo
fun ot_ligation_tables_dispose{n,i:nat | i <= n}(t: OtLigationTables(n,i)): void
fun ot_ligation_tables_read(b: !Buf,h: OtLookupInfo(1),glyphs: int,maximum: &int >> _): OtLigationTablesRead
fun ot_ligation_tables_read_in{nb:nat}(b: !BufN(nb),h: OtLookupInfo(1),glyphs: int,maximum: &int >> _): OtLigationTablesRead
fun ot_ligation_payload(b: !Buf,s: OtSpan,glyphs: int,action: OtLookupKind(1)): GsubLigaturesRead
fun ot_ligation_payload_in{nb:nat}(b: !BufN(nb),s: OtSpan,glyphs: int,action: OtLookupKind(1)): GsubLigaturesRead
fun ot_ligation_charge(b: !Buf,info: GsubLigatureInfo,remaining: &int >> _): bool
fun ot_ligation_charge_in{nb:nat}(b: !BufN(nb),info: GsubLigatureInfo,remaining: &int >> _): bool
fun ot_ligation_tables_query{n,c:nat}(b: !Buf,t: !OtLigationTables(n,n),input: !BufN(c),count: int,start: int,remaining: &int >> _): GsubLigatureMatch
fun ot_ligation_tables_query_n{n,c,nb:nat}(b: !BufN(nb),t: !OtLigationTables(n,n),input: !BufN(c),count: int,start: int,remaining: &int >> _): GsubLigatureMatch
fun ot_ligation_tables_input_n{n,nb:nat}(b: !BufN(nb),t: !OtLigationTables(n,n),glyph: int,remaining: &int >> _): GsubLigatureInputBound
