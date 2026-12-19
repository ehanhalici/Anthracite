staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"

(* Payload-validated direct/extended GSUB type 1 lookup. Cached descriptors
   borrow the same immutable font bytes. GDEF dependencies and glyph eligibility
   belong to outer traversal, not this scalar, allocation-free candidate query. *)
(* The lookup bound to the image it is parsed from (m = the image's n): every subtable and coverage was
   bound once, so a query of it is a proven read with no comparison. *)
fun ot_single_lookup_parse_bound{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int(g)
):<1> OtSingleLookupBoundRead(nb)
fun ot_single_lookup_query_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    lookup: !OtSingleLookupOf(m),
    glyph: natLte(65535)
):<1> GsubSingleResult
fun ot_single_lookup_dispose_of{m:nat}(lookup: OtSingleLookupOf(m)):<1> void
