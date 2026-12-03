#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/position/glyph_position_lookup_workspace_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_workspace.sats"

implement glyph_position_lookup_workspace_make(count, used, lookups, capacity) =
    GlyphPositionLookupWorkspace(
        glyph_position_cache_make(count),
        glyph_position_parents_make(count),
        glyph_position_lookup_graph_stack_make(capacity.frames),
        glyph_position_lookup_graph_map_make(lookups, used, capacity.cells)
    )

implement glyph_position_lookup_workspace_dispose(workspace) = let
    val+ ~GlyphPositionLookupWorkspace(c, parents, stack, map) = workspace
    val () = glyph_position_cache_dispose(c)
    and () = glyph_position_parents_dispose(parents)
    val () = glyph_position_lookup_graph_stack_dispose(stack)
    and () = glyph_position_lookup_graph_map_dispose(map)
in
    ()
end

implement glyph_position_lookup_workspace_commit(workspace, s) = let
    val+ GlyphPositionLookupWorkspace(c, parents, stack, map) = workspace
in
    glyph_position_cache_commit(c, s)
end
