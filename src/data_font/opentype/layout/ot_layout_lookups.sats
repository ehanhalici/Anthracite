staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_lookup_kind_of{kind:int}(
    domain: OtLayoutDomain(kind),
    code: int
):<> Option_vt(OtLookupKind(kind))
(* The wire lookup type code: 1..8 for substitution, 1..9 for positioning. *)
fun ot_lookup_kind_code{kind:int}(action: OtLookupKind(kind)):<> [r:int | 1 <= r; r <= 9] int(r)
fun ot_lookup_dependencies(flags: OtLookupFlags, set: int, caps: OtGdefCapabilities):<> bool
(* The lookup i (a uint16) of a lookup list inside the first m bytes of the image, read with an image of nb >= m
   bytes: the list's offset word is inside the list once the list holds it; one that does not (never a
   validated table) is logged and the lookup is invalid. *)
fun ot_lookup_span_of{nb,m:nat}{lo,ll,lc,i:nat | lo + ll <= m; m <= nb; lc <= 65535; i <= 65535}(
    b: !BufN(nb),
    lookups: OtSpanAt(lo, ll),
    count: int(lc),
    index: int(i)
):<1> OtChildOf(m)
