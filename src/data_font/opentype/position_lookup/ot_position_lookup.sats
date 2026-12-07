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
    glyphs: int
): OtPositionLookupBoundRead(nb)
fun ot_position_lookup_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): OtPositionLookupRead
fun ot_position_lookup_info(lookup: !OtPositionLookup): OtLookupInfo(2)
fun ot_position_lookup_action(lookup: !OtPositionLookup): OtLookupKind(2)
(* Glyph-domain size the lookup was validated against; always a natural number. *)
fun ot_position_lookup_glyphs(lookup: !OtPositionLookup): [n:nat] int(n)
fun ot_position_lookup_dispose(lookup: OtPositionLookup): void
fun ot_position_lookup_dispose_of{m:nat}(lookup: OtPositionLookupOf(m)): void
