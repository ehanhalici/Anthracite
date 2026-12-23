staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

fun ot_substitution_graph_dispose(graph: OtSubstitutionGraph):<1> void
(* All referenced GSUB lookup IDs are certified against one complete immutable font topology. The table was
   parsed over the first m bytes of the image and is read with an image of nb >= m bytes: the graph is bound
   to the image it is parsed from (nb) and carries no length of its own. Context source bytes must outlive
   this linear cache owner. *)
fun ot_substitution_graph_parse_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableOf(1, m),
    font: FaceId,
    glyphs: OtGlyphCount
):<1> OtSubstitutionGraphBoundRead(nb)
fun ot_substitution_graph_dispose_of{m:nat}(graph: OtSubstitutionGraphOf(m)):<1> void
(* The lookups of the graph kept without their subtables because they only delete glyphs. *)
fun ot_substitution_graph_inert{m:nat}(graph: !OtSubstitutionGraphOf(m)):<1> Nat
