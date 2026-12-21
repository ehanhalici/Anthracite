staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"

(* The mark sets of the image: each set's coverage is bound to the image length once, here. *)
fun gdef_marks_parse_n{n:nat}(
    b: !BufN(n),
    header: GdefHeaderInfoOf(n),
    glyphs: OtGlyphCount
):<1> GdefMarksRead
(* The same bound at the capacity n of the image: the sets carry k <= n in the type, so the one who reads
   them with the same image compares nothing. *)
fun gdef_marks_parse_bound{n:nat}(
    b: !BufN(n),
    header: GdefHeaderInfoOf(n),
    glyphs: OtGlyphCount
):<1> GdefMarksBoundRead(n)
(* A set index past the table's count answers false, logged; the coverage of a
   set the table holds is a proven read of an image of nb >= m bytes. *)
fun gdef_mark_contains_n{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    sets: !GdefMarkSetsOf(m),
    index: natLte(65535),
    glyph: natLte(65535)
):<1> bool
(* The length of the image the sets were bound to. *)
fun gdef_mark_image{m:nat}(sets: !GdefMarkSetsOf(m)):<> int(m)
(* Number of mark glyph sets; 0 when the table is absent, never negative. *)
fun gdef_mark_set_count{m:nat}(sets: !GdefMarkSetsOf(m)):<> natLte(65535)
fun gdef_marks_dispose{m:nat}(sets: GdefMarkSetsOf(m)):<1> void
