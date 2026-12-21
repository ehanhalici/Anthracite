staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

(* The table bound to the image's n bytes: its span is checked against the image length once, here;
   its coverages are bound to the capacity. *)
fun gpos_mark_ligature_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount
):<1> GposMarkLigatureBoundRead(nb)
(* component is zero-based and in logical order, even for RTL text. Source-run
   GSUB associations select it; this reader never guesses a last component. The queries of a bound
   table: every probe is a proven read of an image of nb >= m bytes. *)
fun gpos_mark_ligature_query_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkLigatureOf(m),
    mark: natLte(65535),
    target: natLte(65535),
    component: [k:int | k >= ~1] int(k)
):<1> GposMarkLigatureView
(* Component count of the target's ligature group; 0 when the target is not covered (never ~1). *)
fun gpos_mark_ligature_components_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !GposMarkLigatureOf(m),
    target: natLte(65535)
):<1> [n:nat] int(n)
fun gpos_mark_ligature_dispose_of{m:int}(table: GposMarkLigatureOf(m)):<1> void
