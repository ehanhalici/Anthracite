staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
fun gsub_ligature_set(b: !Buf,info: GsubLigatureInfo,index: int): OtChild
fun gsub_ligature_rule(b: !Buf,set: OtSpan,index: int): OtChild
fun gsub_ligatures_validate(b: !Buf,info: GsubLigatureInfo,remaining: &int >> _): Option_vt(OtError)
(* Largest ligature component count over all rules; always a natural number. *)
fun gsub_ligature_maximum(b: !Buf,info: GsubLigatureInfo): [n:nat] int(n)
(* The same over the indexed image: a stored descriptor is bound to it once per call; one outside
   it (never a validated table) is logged and read as an invalid child / the count 0. *)
fun gsub_ligature_set_in{n:nat}(b: !BufN(n),info: GsubLigatureInfo,index: int): OtChild
fun gsub_ligature_rule_in{n:nat}(b: !BufN(n),set: OtSpan,index: int): OtChild
fun gsub_ligature_set_count_in{n:nat}(b: !BufN(n),set: OtChild): [r:nat | r <= 65535] int(r)
fun gsub_ligature_rule_size_in{n:nat}(b: !BufN(n),rule: OtChild): [r:nat | r <= 65535] int(r)
fun gsub_ligatures_validate_in{n:nat}(b: !BufN(n),info: GsubLigatureInfo,remaining: &int >> _): Option_vt(OtError)
fun gsub_ligature_maximum_in{n:nat}(b: !BufN(n),info: GsubLigatureInfo): [r:nat] int(r)
