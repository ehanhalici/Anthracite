staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"

(* The subtable bound to the image's n bytes: its span is checked against the image length once, here,
   and its coverage is bound to the capacity. *)
fun gpos_single_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): GposSingleBoundRead(nb)
(* The query of a bound subtable: every probe is a proven read of an image of nb >= m bytes. *)
fun gpos_single_query_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposSingleOf(m),
    glyph: int
): GposSingleView
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_single_glyphs_of{m:nat}(table: !GposSingleOf(m)): [n:nat] int(n)
fun gpos_single_dispose_of{m:int}(table: GposSingleOf(m)): void
