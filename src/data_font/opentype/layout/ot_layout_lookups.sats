staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
fun ot_lookup_kind_of{kind:int}(domain: OtLayoutDomain(kind),code: int): Option_vt(OtLookupKind(kind))
(* The wire lookup type code: 1..8 for substitution, 1..9 for positioning. *)
fun ot_lookup_kind_code{kind:int}(action: OtLookupKind(kind)): [r:int | 1 <= r; r <= 9] int(r)
fun ot_lookup_dependencies(flags: OtLookupFlags,set: int,caps: OtGdefCapabilities): bool
fun ot_lookup_span(b: !Buf,info: OtLayoutInfo,index: int): OtChild
fun ot_lookup_span_in{nb:nat}(b: !BufN(nb),info: OtLayoutInfo,index: int): OtChild
fun ot_lookup_info{kind:int}(b: !Buf,span: OtSpan,action: OtLookupKind(kind),flags: OtLookupFlags): OtLookupInfo(kind)
fun ot_lookups_validate{kind:int}(b: !Buf,info: OtLayoutInfo,domain: OtLayoutDomain(kind),caps: OtGdefCapabilities): Option_vt(OtError)
