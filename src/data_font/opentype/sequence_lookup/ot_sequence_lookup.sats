staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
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
): OtSequenceLookupBoundRead(kind, nb)
fun ot_multiple_lookup_query_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    lookup: !OtSequenceLookupOf(2, m),
    glyph: int
): GsubSequenceView
fun ot_alternate_lookup_query_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    lookup: !OtSequenceLookupOf(3, m),
    glyph: int,
    choice: int
): GsubSingleResult
fun ot_sequence_lookup_header_of{kind:int}{m:nat}(
    lookup: !OtSequenceLookupOf(kind, m)
): OtLookupInfo(1)
fun ot_sequence_lookup_dispose_of{kind:int}{m:nat}(lookup: OtSequenceLookupOf(kind, m)): void
fun ot_sequence_lookup_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): OtSequenceLookupRead(kind)
(* A Multiple lookup of a substitution graph. One that only deletes glyphs (an empty sequence,
   which reads cleanly under GsubDeletion) is kept with no subtables: the run engine has no
   deletion, so it substitutes nothing and the face's other lookups still run. Any other fault
   rejects it, as ot_sequence_lookup_parse does. *)
fun ot_multiple_lookup_parse{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): OtSequenceLookupRead(2)
fun ot_multiple_lookup_query(b: !Buf, lookup: !OtSequenceLookup(2), glyph: int): GsubSequenceView
fun ot_multiple_lookup_query_n{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(2),
    glyph: int
): GsubSequenceView
(* Stop on actual selection, not merely Coverage: a prior short or empty set
   can decline this choice, allowing a later subtable to apply it. *)
fun ot_alternate_lookup_query(
    b: !Buf,
    lookup: !OtSequenceLookup(3),
    glyph: int,
    choice: int
): GsubSingleResult
fun ot_alternate_lookup_query_n{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(3),
    glyph: int,
    choice: int
): GsubSingleResult
fun ot_sequence_lookup_header{kind:int}(lookup: !OtSequenceLookup(kind)): OtLookupInfo(1)
(* Glyph-domain size the lookup was validated against; always a natural number. *)
fun ot_sequence_lookup_glyphs{kind:int}(lookup: !OtSequenceLookup(kind)): [n:nat] int(n)
fun ot_sequence_lookup_dispose{kind:int}(lookup: OtSequenceLookup(kind)): void
