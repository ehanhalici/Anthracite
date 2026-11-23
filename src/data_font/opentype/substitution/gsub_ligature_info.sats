staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
(* Validated immutable descriptor. Native lookup arrays use this query without
   constructing a heap-allocated linear table wrapper per candidate glyph. *)
fun gsub_ligature_info_query{c:nat}(b: !Buf,info: GsubLigatureInfo,input: !BufN(c),count: int,start: int,remaining: &int >> _): GsubLigatureMatch
fun gsub_ligature_info_input(b: !Buf,info: GsubLigatureInfo,glyph: int,remaining: &int >> _): GsubLigatureInputBound
