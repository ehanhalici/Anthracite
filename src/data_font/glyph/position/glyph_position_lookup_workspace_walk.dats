#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/position/glyph_position_lookup_workspace_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_workspace.sats"

implement glyph_position_lookup_workspace_walk(
    b,
    g,
    m,
    s,
    meta,
    scale,
    selection,
    d,
    lookup,
    w,
    workspace,
    remaining,
    matches
) = let
    val+ @GlyphPositionLookupWorkspace(c, parents, stack, map) = workspace
    val walked = glyph_position_lookup_graph_walk(
        b,
        g,
        m,
        s,
        meta,
        scale,
        c,
        selection,
        d,
        lookup,
        parents,
        w,
        stack,
        map,
        remaining
    )
    prval () = fold@(workspace)
    val () = matches := glyph_count_sum(matches, walked.matches)
in
    walked.status
end
