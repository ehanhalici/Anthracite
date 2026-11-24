staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
fun gsub_sequences_parse_work{kind:int}(b: !Buf,span: OtSpan,glyphs: int,
  domain: GsubSequenceDomain(kind),remaining: &int >> _): GsubSequencesRead(kind)
fun gsub_sequences_parse_work_in{kind:int}{nb:nat}(b: !BufN(nb),span: OtSpan,glyphs: int,
  domain: GsubSequenceDomain(kind),remaining: &int >> _): GsubSequencesRead(kind)
fun gsub_alternate_select_info_in{n:nat}(b: !BufN(n),info: GsubSequenceInfo,glyph: int,choice: int): GsubSingleResult
fun gsub_sequences_validate{kind:int}(b: !Buf,info: GsubSequenceInfo,
  domain: GsubSequenceDomain(kind),remaining: &int >> _): Option_vt(OtError)
(* The same over the indexed image: a stored descriptor is bound to it once per call. *)
fun gsub_sequence_child_in{n:nat}(b: !BufN(n),info: GsubSequenceInfo,index: int): OtChild
fun gsub_sequences_query_info_in{n:nat}(b: !BufN(n),info: GsubSequenceInfo,glyph: int): GsubSequenceView
fun gsub_sequences_validate_in{n:nat}{kind:int}(b: !BufN(n),info: GsubSequenceInfo,
  domain: GsubSequenceDomain(kind),remaining: &int >> _): Option_vt(OtError)
