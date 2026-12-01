#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_graph_types.sats"
staload "data_font/glyph/position/glyph_position_graph.sats"
staload "mem.sats"
#include "mem_array.hats"

implement glyph_position_graph_make{n}(n) = let
    val origins = mem_array_make_elt<GlyphPositionOrigin>(i2sz(n), @{x = 0LL, y = 0LL})
    val states = mem_array_make_elt<GlyphPositionVisit>(i2sz(n), PositionFresh())
    val path = mem_array_make_elt<GlyphLink(n)>(i2sz(n), ~1)
in
    GlyphPositionGraph(n, origins, states, path)
end

implement glyph_position_graph_dispose(g) = let
    val+ ~GlyphPositionGraph(n, o, s, p) = g
    val () = mem_array_free(o, i2sz(n))
    and () = mem_array_free(s, i2sz(n))
in
    mem_array_free(p, i2sz(n))
end

implement glyph_position_graph_visit(g, node) = let
    val+ GlyphPositionGraph(n, o, s, p) = g
in
    arrayptr_get_at<GlyphPositionVisit>(s, i2sz(node))
end

implement glyph_position_graph_set_visit(g, node, v) = let
    val+ GlyphPositionGraph(n, o, s, p) = g
in
    arrayptr_set_at<GlyphPositionVisit>(s, i2sz(node), v)
end

implement glyph_position_graph_origin(g, node) = let
    val+ GlyphPositionGraph(n, o, s, p) = g
in
    arrayptr_get_at<GlyphPositionOrigin>(o, i2sz(node))
end

implement glyph_position_graph_set_origin(g, node, v) = let
    val+ GlyphPositionGraph(n, o, s, p) = g
in
    arrayptr_set_at<GlyphPositionOrigin>(o, i2sz(node), v)
end

implement glyph_position_graph_push{n,d}(g, depth, node) = let
    val+ GlyphPositionGraph(n, o, s, p) = g
in
    arrayptr_set_at<GlyphLink(n)>(p, i2sz(depth), node)
end

implement glyph_position_graph_path{n,d}(g, depth) = let
    val+ GlyphPositionGraph(n, o, s, p) = g
in
    arrayptr_get_at<GlyphLink(n)>(p, i2sz(depth))
end

implement glyph_position_graph_node(g, id) = let
    val+ GlyphPositionGraph(n, o, s, p) = g
    val k = airlock_int(id)
in
    if k < 0 then
        @{found = false, at = 0}
    else if k < n then
        @{found = true, at = k}
    else
        @{found = false, at = 0}
end
