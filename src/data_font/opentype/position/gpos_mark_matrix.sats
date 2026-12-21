staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"

(* The table bound to the image's n bytes: its span is checked against the image length once, here;
   its coverages are bound to the capacity. *)
fun gpos_mark_matrix_parse_bound{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount,
    domain: GposMarkMatrixDomain(kind)
):<1> GposMarkMatrixBoundRead(kind, nb)
(* The scheduler chooses the preceding base/mark and associates source clusters.
   This reader only resolves the font's corresponding attachment anchors. The queries of a bound
   table: every probe is a proven read of an image of nb >= m bytes. A mark or target that is not
   covered, or a class row outside the target cache, is a no-match. *)
fun gpos_mark_matrix_query_bound{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkMatrixOf(kind, m),
    mark: natLte(65535),
    target: natLte(65535)
):<1> GposMarkMatrixView
fun gpos_mark_matrix_target_bound{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkMatrixOf(kind, m),
    glyph: natLte(65535)
):<1> bool
fun gpos_mark_matrix_dispose_of{kind:int}{m:int}(table: GposMarkMatrixOf(kind, m)):<1> void
