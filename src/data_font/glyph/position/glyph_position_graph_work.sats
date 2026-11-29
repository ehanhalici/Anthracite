staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_graph_types.sats"

fun glyph_position_graph_parent(mode: GlyphPositionGraphMode, position: GlyphPosition): GlyphLinkId
fun glyph_position_graph_change{n:nat}(
    graph: !GlyphPositionGraph(n),
    mode: GlyphPositionGraphMode,
    node: GlyphNode(n),
    position: GlyphPosition,
    parent: GlyphPosition
): GlyphPositionChange
fun glyph_position_graph_chain{n:nat}(
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n),
    graph: !GlyphPositionGraph(n),
    mode: GlyphPositionGraphMode,
    node: GlyphNode(n)
): GlyphPositionStatus
