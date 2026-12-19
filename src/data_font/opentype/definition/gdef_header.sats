staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"

(* Header and immediate offset validation only; this is not full GDEF parsing. *)
fun gdef_header_parse(b: !Buf, span: OtSpan):<1> GdefHeaderRead
fun gdef_header_parse_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
):<1> GdefHeaderReadOf(n)
fun gdef_header_info_of{n:nat}(header: GdefHeaderInfoOf(n)):<> GdefHeaderInfo
(* A stored header bound to the image of n bytes (each child inside it); None when one is not. *)
fun gdef_header_bind{n:nat}(b: !BufN(n), header: GdefHeaderInfo):<> Option_vt(GdefHeaderInfoOf(n))
