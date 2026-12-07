staload "mem.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

fun ot_substitution_graph_dispose(graph: OtSubstitutionGraph): void
(* All referenced GSUB lookup IDs are certified against one complete immutable font topology. The table was
   parsed over the first m bytes of the image and is read with an image of nb >= m bytes: the graph is bound
   to the image it is parsed from (nb) and carries no length of its own. Context source bytes must outlive
   this linear cache owner. *)
fun ot_substitution_graph_parse_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableOf(1, m),
    font: int,
    glyphs: int
): OtSubstitutionGraphBoundRead(nb)
fun ot_substitution_graph_dispose_of{m:nat}(graph: OtSubstitutionGraphOf(m)): void

(* A graph is bound to the first m bytes of the image it is parsed from. It is applied with an image of
   nb bytes only when m <= nb: the one comparison of a graph application, after which every lookup and
   context program of it is a proven read. *)
fun ot_substitution_graph_image_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb)
