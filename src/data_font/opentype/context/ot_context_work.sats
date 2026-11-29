staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The set at index of the context: sp is info.span bound to the image. *)
fun ot_context_set{n,o,l,m:nat | o + l <= n; m <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(m),
    index: int
): OtChildOf(n)
fun ot_context_rule{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    set: OtSpanAt(o, l),
    index: int
): OtChildOf(n)
fun ot_context_validate{kind:int}{n,o,l,m:nat | o + l <= n; m <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind)
): Option_vt(OtError)
fun ot_context_fields{m:nat}(info: &OtContextInfoOf(m)): Buf
