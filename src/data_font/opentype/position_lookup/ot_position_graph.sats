staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"

fun ot_position_graph_dispose(graph: OtPositionGraph): void
(* Parse every lookup within one immutable, validated GPOS topology. Context action references are certified
   against that topology's full lookup count. The table was parsed over the first m bytes of the image and is
   read with an image of nb >= m bytes: the graph is bound to the image it is parsed from (nb) and carries no
   length of its own. Parent font bytes must outlive the resulting graph. *)
fun ot_position_graph_parse_bound{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    table: !OtLayoutTableOf(2, m),
    font: int,
    glyphs: int
): OtPositionGraphBoundRead(nb)
fun ot_position_graph_dispose_of{m:nat}(graph: OtPositionGraphOf(m)): void
(* A graph is bound to the first m bytes of the image it is parsed from. It is read with an image of nb
   bytes only when m <= nb: the one comparison of a graph application, after which every lookup of it
   is a proven read. *)
fun ot_position_graph_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb)
(* The bind-mismatch log of the position graph application is the lookup one: every lookup of the graph
   is bound to that image length. The application is answered as a rejection. *)
fun ot_position_graph_refused(): void
