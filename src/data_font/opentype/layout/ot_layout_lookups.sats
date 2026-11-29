staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_lookup_kind_of{kind:int}(
    domain: OtLayoutDomain(kind),
    code: int
): Option_vt(OtLookupKind(kind))
(* The wire lookup type code: 1..8 for substitution, 1..9 for positioning. *)
fun ot_lookup_kind_code{kind:int}(action: OtLookupKind(kind)): [r:int | 1 <= r; r <= 9] int(r)
fun ot_lookup_dependencies(flags: OtLookupFlags, set: int, caps: OtGdefCapabilities): bool
fun ot_lookup_span{nb:nat}(b: !BufN(nb), info: OtLayoutInfo, index: int): OtChild
