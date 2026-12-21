staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"

(* The subtable bound to the image's n bytes: its span is checked against the image length once, here;
   its coverage, class definitions and sets are bound to the capacity. *)
fun gpos_pair_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount
):<1> GposPairBoundRead(nb)
(* The query of a bound subtable: every probe is a proven read of an image of nb >= m bytes. A glyph
   outside the validated domain is a miss. Logical glyph order. Lookup filtering and the
   next-candidate scheduler are the caller's job; progress distinguishes absent from present-zero
   value2. *)
fun gpos_pair_query_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposPairsOf(m),
    first: natLte(65535),
    second: natLte(65535)
):<1> GposPairView
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_pair_glyphs_of{m:nat}(table: !GposPairsOf(m)):<> [n:nat] int(n)
fun gpos_pair_dispose_of{m:int}(table: GposPairsOf(m)):<1> void
