staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_layout_parse{kind:int}(
    b: !Buf,
    span: OtSpan,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): OtLayoutRead(kind)
fun ot_layout_info{kind:int}(table: !OtLayoutTable(kind, 0)): OtLayoutInfo
(* The same for a table proven inside the image (a directory slot of the bound face). *)
fun ot_layout_parse_n{kind:int}{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): OtLayoutRead(kind)
