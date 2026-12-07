staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"

(* Parse every lookup within one immutable, validated GPOS topology. Context
   action references are certified against that topology's full lookup count.
   Parent font bytes must outlive the resulting graph. *)
fun ot_position_graph_parse{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(2, 0),
    font: int,
    glyphs: int
): OtPositionGraphRead
fun ot_position_graph_dispose(graph: OtPositionGraph): void
(* The same bound to the image it is parsed from (m = the image's nb), carrying no length of its own. *)
fun ot_position_graph_parse_bound{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(2, 0),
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
