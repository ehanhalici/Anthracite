staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"

(* The subtable bound to the image's n bytes: its span is checked against the image length once, here,
   and its coverage is bound to the capacity. *)
fun gpos_cursive_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): GposCursiveBoundRead(nb)
(* The queries of a bound subtable: every probe is a proven read of an image of nb >= m bytes. *)
fun gpos_cursive_query_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposCursiveOf(m),
    glyph: int
): GposCursiveView
fun gpos_cursive_pair_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposCursiveOf(m),
    first: int,
    second: int
): GposCursivePair
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_cursive_glyphs_of{m:nat}(table: !GposCursiveOf(m)): [n:nat] int(n)
fun gpos_cursive_dispose_of{m:int}(table: GposCursiveOf(m)): void
