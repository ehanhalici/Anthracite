#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/position/glyph_position_lookup_workspace_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_workspace.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"
staload "data_font/glyph/position/glyph_position_stage_work.sats"

(* Reads the lookup id word count - left, which is below the count while a lookup is left to walk. A walk that
   returns ready has visited every lookup. *)
fun walk{nb:nat}{n,f,c,q:nat | 4 * q <= c; f <= q}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    b: !BufN(nb),
    g: !OtPositionGraph,
    ids: !BufN(c),
    count: int(q),
    selection: GlyphSelection,
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    d: GlyphPositionDirection,
    w: !GlyphContextWindow,
    workspace: !GlyphPositionLookupWorkspace(n),
    remaining: &int >> int,
    matches: &int >> int
): GlyphPositionStatus =
    if left = 0 then
        PositionReady()
    else let
        val status = glyph_position_lookup_workspace_walk(
            b,
            g,
            m,
            s,
            meta,
            scale,
            selection,
            d,
            bufn_get32(ids, count - left),
            w,
            workspace,
            remaining,
            matches
        )
    in
        if not(glyph_position_ready(status)) then
            status
        else
            walk(
                left - 1,
                b,
                g,
                ids,
                count,
                selection,
                m,
                s,
                meta,
                scale,
                d,
                w,
                workspace,
                remaining,
                matches
            )
    end

implement glyph_position_stage_walk(
    b,
    stage,
    m,
    s,
    meta,
    scale,
    d,
    w,
    workspace,
    remaining,
    matches
) = let
    val+ GlyphPositionStage(g, ids, selection, count) = stage
in
    walk(count, b, g, ids, count, selection, m, s, meta, scale, d, w, workspace, remaining, matches)
end
