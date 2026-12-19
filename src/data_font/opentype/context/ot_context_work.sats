staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The set at index of the context: sp is info.span bound to the image. *)
fun ot_context_set{n,o,l,m:nat | o + l <= n; o + l <= SZ_MAX; m <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(m),
    index: natLte(65535)
):<1> OtChildSzOf(n)
(* The rule at index of a set whose c offset words lie inside it: every read is proven. *)
fun ot_context_rule{n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; i < c}(
    b: !BufN(n),
    set: OtSpanAt(o, l),
    count: int(c),
    index: int(i)
):<1> OtChildSzOf(n)
fun ot_context_validate{kind:int}{n,o,l,m:nat | o + l <= n; o + l <= SZ_MAX; m <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind)
):<1> Option_vt(OtError)
fun ot_context_fields{m:nat}(info: &OtContextInfoOf(m)):<1> Buf
