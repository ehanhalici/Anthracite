staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

typedef OtExtensionInfo(kind:int) = @{
    span = OtSpan,
    action = OtLookupKind(kind)
}

datavtype OtExtensionRead(kind:int) =
    | ExtensionAccepted(kind) of OtExtensionInfo(kind)
    | ExtensionRejected(kind) of OtError

(* Extension format 1 resolves a checked Offset32 and a non-extension kind.
   The returned target still needs its action-specific payload reader. *)
fun ot_extension_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    domain: OtLayoutDomain(kind)
):<1> OtExtensionRead(kind)
(* Every extension in one outer lookup must resolve to the same action.
   Header validation does not certify the resolved primitive payload. The floor of a caller that
   keeps it as a plain number is lifted at this entry. *)
fun ot_extension_lookup_validate{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    domain: OtLayoutDomain(kind),
    count: natLte(65535),
    floor: int
):<1> Option_vt(OtError)
(* The same for a floor the caller holds as a size (the first byte past the subtable offsets). *)
fun ot_extension_lookup_validate_at{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    domain: OtLayoutDomain(kind),
    count: natLte(65535),
    floor: Sz
):<1> Option_vt(OtError)
fun ot_lookup_extension_validate{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    action: OtLookupKind(kind),
    count: natLte(65535),
    floor: Sz
):<1> Option_vt(OtError)
(* The same over the image while the table is parsed: every read is a proven index. *)
fun ot_extension_parse_n{n,o,l:nat | o + l <= n}{kind:int}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind)
):<1> OtExtensionRead(kind)
fun ot_extension_lookup_validate_n
    {n,o,l,c:nat | o + l <= n; c <= 65535; 6 + 2 * c <= l}
    {f:int | 6 + 2 * c <= f; f <= l}
    {kind:int}
(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind),
    count: int(c),
    floor: int(f)
):<1> Option_vt(OtError)
fun ot_lookup_extension_validate_n
    {n,o,l,c:nat | o + l <= n; c <= 65535; 6 + 2 * c <= l}
    {f:int | 6 + 2 * c <= f; f <= l}
    {kind:int}
(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    action: OtLookupKind(kind),
    count: int(c),
    floor: int(f)
):<1> Option_vt(OtError)
