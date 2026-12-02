staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"

(* The lookup bound to the image it is parsed from (m = the image's n): every subtable and coverage was bound
   once, so a query of it is a proven read with no comparison. *)
fun ot_ligation_lookup_parse_bound{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int(g)
): OtLigationLookupBoundRead(nb)
fun ot_ligation_lookup_query_bound{nb,c,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLigationLookupOf(m),
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &int >> _
): GsubLigatureMatch
fun ot_ligation_lookup_info_of{m:nat}(t: !OtLigationLookupOf(m)): OtLookupInfo(1)
fun ot_ligation_lookup_dispose_of{m:nat}(t: OtLigationLookupOf(m)): void
fun ot_ligation_lookup_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): OtLigationLookupRead
fun ot_ligation_lookup_info(t: !OtLigationLookup): OtLookupInfo(1)
(* Glyph-domain size the lookup was validated against; always a natural number. *)
fun ot_ligation_lookup_glyphs(t: !OtLigationLookup): [n:nat] int(n)
(* Largest ligature component count over all subtables; always a natural number. *)
fun ot_ligation_lookup_maximum(t: !OtLigationLookup): [n:nat] int(n)
fun ot_ligation_lookup_dispose(t: OtLigationLookup): void
fun ot_ligation_lookup_query{nb,c:nat}(
    b: !BufN(nb),
    t: !OtLigationLookup,
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &int >> _
): GsubLigatureMatch
