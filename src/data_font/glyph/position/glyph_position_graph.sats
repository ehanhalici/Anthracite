staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_graph_types.sats"

fun glyph_position_graph_make{n:nat}(count: int(n)): GlyphPositionGraph(n)
(* Range gate for a link id (a node id or -1) against the graph's node count: -1 and ids from n up are not found. *)
fun glyph_position_graph_node{n:nat}(
    graph: !GlyphPositionGraph(n),
    id: GlyphLinkId
): GlyphNodeRef(n)
fun glyph_position_graph_dispose{n:nat}(graph: GlyphPositionGraph(n)): void
fun glyph_position_graph_visit{n:nat}(
    graph: !GlyphPositionGraph(n),
    node: GlyphNode(n)
): GlyphPositionVisit
fun glyph_position_graph_set_visit{n:nat}(
    graph: !GlyphPositionGraph(n),
    node: GlyphNode(n),
    state: GlyphPositionVisit
): void
fun glyph_position_graph_origin{n:nat}(
    graph: !GlyphPositionGraph(n),
    node: GlyphNode(n)
): GlyphPositionOrigin
fun glyph_position_graph_set_origin{n:nat}(
    graph: !GlyphPositionGraph(n),
    node: GlyphNode(n),
    origin: GlyphPositionOrigin
): void
(* The path column holds at most one node per slot; depth is a slot below n. *)
fun glyph_position_graph_push{n,d:nat | d < n}(
    graph: !GlyphPositionGraph(n),
    depth: int(d),
    node: GlyphNode(n)
): void
fun glyph_position_graph_path{n,d:nat | d < n}(
    graph: !GlyphPositionGraph(n),
    depth: int(d)
): GlyphLink(n)
fun glyph_position_graph_prefix{n:nat}(
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n),
    graph: !GlyphPositionGraph(n),
    direction: GlyphPositionDirection
): GlyphPositionStatus
fun glyph_position_graph_resolve{n:nat}(
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n),
    graph: !GlyphPositionGraph(n),
    mode: GlyphPositionGraphMode
): GlyphPositionStatus
