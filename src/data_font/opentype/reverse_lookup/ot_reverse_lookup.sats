staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"

(* The lookup bound to the image it is parsed from (m = the image's n): every subtable and coverage was
   bound once, so a holder of it reads with no comparison against the image. *)
fun ot_reverse_lookup_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): OtReverseLookupBoundRead(nb)
fun ot_reverse_lookup_dispose_of{m:nat}(lookup: OtReverseLookupOf(m)): void
fun ot_reverse_lookup_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): OtReverseLookupRead
fun ot_reverse_lookup_dispose(lookup: OtReverseLookup): void
