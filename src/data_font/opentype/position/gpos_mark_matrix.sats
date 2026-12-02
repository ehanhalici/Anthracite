staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"

fun gpos_mark_matrix_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixRead(kind)
(* The subtable lies in the first m bytes of the image (the length the caller bound it to); the
   tables the parse stores carry that m. *)
fun gpos_mark_matrix_parse_n{kind:int}{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    image: int(m),
    span: OtSpanAt(o, l),
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): GposMarkMatrixRead(kind)
(* The scheduler chooses the preceding base/mark and associates source clusters.
   This reader only resolves the font's corresponding attachment anchors. *)
fun gpos_mark_matrix_query{kind:int}(
    b: !Buf,
    table: !GposMarkMatrix(kind),
    mark: int,
    target: int
): GposMarkMatrixView
fun gpos_mark_matrix_query_n{kind:int}{nb:nat}(
    b: !BufN(nb),
    table: !GposMarkMatrix(kind),
    mark: int,
    target: int
): GposMarkMatrixView
fun gpos_mark_matrix_dispose{kind:int}(table: GposMarkMatrix(kind)): void
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_mark_matrix_glyphs{kind:int}(table: !GposMarkMatrix(kind)): [n:nat] int(n)
fun gpos_mark_matrix_target_n{kind:int}{nb:nat}(
    b: !BufN(nb),
    table: !GposMarkMatrix(kind),
    glyph: int
): bool
