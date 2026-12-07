staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

(* The table bound to the image's n bytes: its span is checked against the image length once, here;
   its coverages are bound to the capacity. *)
fun gpos_mark_ligature_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): GposMarkLigatureBoundRead(nb)
(* component is zero-based and in logical order, even for RTL text. Source-run
   GSUB associations select it; this reader never guesses a last component. The queries of a bound
   table: every probe is a proven read of an image of nb >= m bytes. *)
fun gpos_mark_ligature_query_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkLigatureOf(m),
    mark: int,
    target: int,
    component: int
): GposMarkLigatureView
(* Component count of the target's ligature group; 0 when the target is not covered (never ~1). *)
fun gpos_mark_ligature_components_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkLigatureOf(m),
    target: int
): [n:nat] int(n)
(* Glyph-domain size the table was validated against; always a natural number. *)
fun gpos_mark_ligature_glyphs_of{m:nat}(table: !GposMarkLigatureOf(m)): [n:nat] int(n)
fun gpos_mark_ligature_dispose_of{m:int}(table: GposMarkLigatureOf(m)): void
