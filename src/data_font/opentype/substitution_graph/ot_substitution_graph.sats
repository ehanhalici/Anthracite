staload "mem.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

(* All referenced GSUB lookup IDs are certified against one complete immutable
   font topology. Context source bytes must outlive this linear cache owner. *)
fun ot_substitution_graph_parse{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(1, 0),
    font: int,
    glyphs: int
): OtSubstitutionGraphRead
fun ot_substitution_graph_dispose(graph: OtSubstitutionGraph): void
(* The same bound to the image it is parsed from (m = the image's nb), carrying no length of its own. *)
fun ot_substitution_graph_parse_bound{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(1, 0),
    font: int,
    glyphs: int
): OtSubstitutionGraphBoundRead(nb)
fun ot_substitution_graph_dispose_of{m:nat}(graph: OtSubstitutionGraphOf(m)): void

(* A graph is bound to the first m bytes of the image it is parsed from. It is applied with an image of
   nb bytes only when m <= nb: the one comparison of a graph application, after which every lookup and
   context program of it is a proven read. *)
fun ot_substitution_graph_image_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb)
