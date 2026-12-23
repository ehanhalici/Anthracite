staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The set at index of the c sets of a table. *)
fun ot_context_set
    {n:nat}
    {o,l,h,c,i:nat | o + l <= n; o + l <= SZ_MAX; h <= 12; c <= 65535; h + 2 * c <= l; i < c}
(b: !BufN(n), sets: OtContextSetsAt(o, l, h, c), index: int(i)):<1> OtChildSzOf(n)
(* The rule at index of a set whose c offset words lie inside it: every read is proven. *)
fun ot_context_rule{n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; i < c}(
    b: !BufN(n),
    set: OtSpanAt(o, l),
    count: int(c),
    index: int(i)
):<1> OtChildSzOf(n)
(* Validates every pattern of the table and leaves the longest runs of them in limits. *)
fun ot_context_validate{kind:int}{n,m:nat | m <= n}(
    b: !BufN(n),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    limits: &OtContextLimits >> OtContextLimits
):<1> Option_vt(OtError)
fun ot_context_fields{m:nat}(info: &OtContextInfoOf(m)):<1> Buf
