staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The stored descriptors of a table parsed over the image of m bytes: each span is inside the image. *)
fun ot_layout_table_info{kind:int}{m,fc:nat}(
    table: !OtLayoutTableAt(kind, m, fc)
):<> OtLayoutTableInfoAt(m, fc)
(* A table proven inside the image (a directory slot of the bound face): the result is bound to that
   image (n bytes), so its queries over the same image compare nothing. *)
fun ot_layout_parse_n{kind:int}{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
):<1> OtLayoutBoundRead(kind, n)
fun ot_layout_dispose_of{kind:int}{m:nat}(table: OtLayoutTableOf(kind, m)):<> void
