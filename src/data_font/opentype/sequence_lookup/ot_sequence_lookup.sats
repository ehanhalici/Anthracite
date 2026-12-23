staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"

(* Direct and uniformly extended GSUB 2/3. Descriptors borrow immutable font
   bytes. Querying never reboxes payloads or reparses their headers. *)
(* The lookup bound to the image it is parsed from (m = the image's n): every subtable and coverage was bound
   once, so a query of it is a proven read with no comparison. *)
fun ot_sequence_lookup_parse_bound{kind:int}{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int(g),
    domain: GsubSequenceDomain(kind)
):<1> OtSequenceLookupBoundRead(kind, nb)
fun ot_multiple_lookup_query_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    lookup: !OtSequenceLookupOf(2, m),
    glyph: natLte(65535)
):<1> GsubSequenceViewOf(n)
fun ot_alternate_lookup_query_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    lookup: !OtSequenceLookupOf(3, m),
    glyph: natLte(65535),
    choice: Nat
):<1> GsubAlternateResult
fun ot_sequence_lookup_dispose_of{kind:int}{m:nat}(lookup: OtSequenceLookupOf(kind, m)):<1> void
(* A Multiple lookup of a substitution graph, bound to the image it is parsed from (m = the image's n).
   One that only deletes glyphs (an empty sequence, which reads cleanly under GsubDeletion) is kept with
   no subtables: the run engine has no deletion, so it substitutes nothing and the face's other lookups
   still run (ot_multiple_lookup_inert_of tells it, ot_substitution_graph_inert counts them for the shell).
   Any other fault rejects it, as ot_sequence_lookup_parse_bound does. *)
fun ot_multiple_lookup_parse_bound{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int(g)
):<1> OtSequenceLookupBoundRead(2, nb)
(* A lookup whose header h lists subtables and that was kept with none: it only deletes glyphs. *)
fun ot_multiple_lookup_inert_of{m:nat}(
    h: OtLookupInfo(1),
    lookup: !OtSequenceLookupOf(2, m)
):<> bool
