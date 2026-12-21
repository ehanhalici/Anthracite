staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"

(* Immutable font bytes must outlive this owner. GPOS 1..6 and uniform
   extension lookup 9 are executable; 7/8 fail explicitly, never fall through. The lookup of the
   result is bound to the image's capacity: every subtable and coverage was bound once, so a
   query of it is a proven read with no comparison. *)
fun ot_position_lookup_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount
):<1> OtPositionLookupBoundRead(nb)
fun ot_position_lookup_parse{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount
):<1> OtPositionLookupRead
fun ot_position_lookup_dispose(lookup: OtPositionLookup):<1> void
fun ot_position_lookup_dispose_of{m:int}(lookup: OtPositionLookupOf(m)):<1> void
