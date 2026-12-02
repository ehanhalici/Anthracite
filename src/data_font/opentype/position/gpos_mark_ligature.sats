staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

fun gpos_mark_ligature_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): GposMarkLigatureRead
(* The subtable lies in the first m bytes of the image (the length the caller bound it to); the
   tables the parse stores carry that m. *)
fun gpos_mark_ligature_parse_n{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    image: int(m),
    span: OtSpanAt(o, l),
    glyphs: int
): GposMarkLigatureRead
(* component is zero-based and in logical order, even for RTL text. Source-run
   GSUB associations select it; this reader never guesses a last component. *)
fun gpos_mark_ligature_query(
    b: !Buf,
    table: !GposMarkLigature,
    mark: int,
    target: int,
    component: int
): GposMarkLigatureView
fun gpos_mark_ligature_query_n{nb:nat}(
    b: !BufN(nb),
    table: !GposMarkLigature,
    mark: int,
    target: int,
    component: int
): GposMarkLigatureView
fun gpos_mark_ligature_dispose(table: GposMarkLigature): void
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_mark_ligature_glyphs(table: !GposMarkLigature): [n:nat] int(n)
(* Component count of the target's ligature group; 0 when the target is not covered (never ~1). *)
fun gpos_mark_ligature_components_n{nb:nat}(
    b: !BufN(nb),
    table: !GposMarkLigature,
    target: int
): [n:nat] int(n)
