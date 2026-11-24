staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
datavtype OtLookupHeaderRead(kind:int) = LookupHeaderAccepted(kind) of OtLookupInfo(kind)
  | LookupHeaderRejected(kind) of OtError
fun ot_lookup_header_parse{kind:int}(b: !Buf,span: OtSpan,domain: OtLayoutDomain(kind)): OtLookupHeaderRead(kind)
(* The first byte past the lookup header and its subtable offsets. ~1 only for a negative
   count, which ot_lookup_header_parse rejects; it is logged. *)
fun ot_lookup_header_floor{kind:int}(header: OtLookupInfo(kind)): [r:int | r >= ~1] int(r)
fun ot_lookup_header_parse_n{kind:int}{n,o,l:nat | o + l <= n}(b: !BufN(n),span: OtSpanAt(o,l),domain: OtLayoutDomain(kind)): OtLookupHeaderRead(kind)
