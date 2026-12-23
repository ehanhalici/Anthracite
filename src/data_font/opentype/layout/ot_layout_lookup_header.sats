staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

datavtype OtLookupHeaderRead(kind:int) =
      LookupHeaderAccepted(kind) of OtLookupInfo(kind)
    | LookupHeaderRejected(kind) of OtError

fun ot_lookup_header_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    domain: OtLayoutDomain(kind)
):<1> OtLookupHeaderRead(kind)
(* The first byte past the lookup header and its subtable offsets: the count is a uint16 in the
   descriptor's type, so the floor has no failing case. *)
fun ot_lookup_header_floor{kind:int}(
    header: OtLookupInfo(kind)
):<> [r:int | 6 <= r; r <= 131078] int(r)
fun ot_lookup_header_parse_n{kind:int}{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    domain: OtLayoutDomain(kind)
):<1> OtLookupHeaderRead(kind)
(* The subtable i of a stored lookup header (its span and floor): the offset word is read once the
   span is bound to the image and the word is inside it; a word outside (never a validated
   header) is an invalid subtable, which every caller answers with an OtBounds rejection. *)
fun ot_lookup_subtable_child_in{n:nat}(
    b: !BufN(n),
    span: OtSpan,
    floor: Nat,
    index: natLte(65535)
):<1> OtChildOf(n)
