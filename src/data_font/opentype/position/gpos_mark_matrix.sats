staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"

(* The table bound to the image's n bytes: its span is checked against the image length once, here;
   its coverages are bound to the capacity. *)
fun gpos_mark_matrix_parse_bound{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixBoundRead(kind, nb)
(* The scheduler chooses the preceding base/mark and associates source clusters.
   This reader only resolves the font's corresponding attachment anchors. The queries of a bound
   table: every probe is a proven read of an image of nb >= m bytes. A mark or target that is not
   covered, or a class row outside the target cache, is a no-match. *)
fun gpos_mark_matrix_query_bound{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkMatrixOf(kind, m),
    mark: int,
    target: int
): GposMarkMatrixView
fun gpos_mark_matrix_target_bound{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkMatrixOf(kind, m),
    glyph: int
): bool
(* The domain (base or mark attachment) the table was parsed for. *)
fun gpos_mark_matrix_domain_of{kind:int}{m:nat}(
    table: !GposMarkMatrixOf(kind, m)
): GposMarkMatrixDomain(kind)
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_mark_matrix_glyphs_of{kind:int}{m:nat}(table: !GposMarkMatrixOf(kind, m)): [n:nat] int(n)
fun gpos_mark_matrix_dispose_of{kind:int}{m:int}(table: GposMarkMatrixOf(kind, m)): void
