staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
(* Descriptor i of n occupies words 5i .. 5i+4; i < n and 20n <= c prove every offset. *)
fun gdef_mark_descriptor_put{c,n,i:nat | i < n; 20*n <= c}(descriptors: !BufN(c),count: int(n),index: int(i),coverage: OtCoverageInfo): void
fun gdef_mark_descriptor_get{c,n,i:nat | i < n; 20*n <= c}(descriptors: !BufN(c),count: int(n),index: int(i)): OtCoverageInfo
