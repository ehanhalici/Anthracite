#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/position/glyph_position_lookup_workspace_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_workspace.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"
staload "data_font/glyph/position/glyph_position_stage_work.sats"
staload "data_font/glyph/position/glyph_position_stage.sats"
staload "data_font/opentype/position_lookup/ot_position_graph.sats"

fun execute{nb:nat}{gp:nat | gp <= nb}{c,q:nat | 4 * q <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    ids: !BufN(c),
    count: int(q),
    selection: GlyphSelection,
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    d: GlyphPositionDirection,
    w: !GlyphContextWindow,
    capacity: GlyphPositionLookupGraphCapacity
): GlyphPositionStageResult = let
    val+ @PositionAccumulating(run, scale) = p
    val+ @GlyphRun(phase, meta, s) = run
    var read: GlyphRunMeta = meta
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, total, filled) = entries
    val workspace =
        glyph_position_lookup_workspace_make(glyph_storage_count(s), meta.used, total, capacity)
    var matches: int = 0
    and remaining: int = isub(GLYPH_WORK_BUDGET, imul(meta.live, iadd(total, 1)))
    val prepared = glyph_position_lookup_workspace_prepare(b, g, m, s, read, selection, workspace)
    val status =
        if glyph_position_ready(prepared) then
            glyph_position_stage_walk(
                b,
                g,
                ids,
                count,
                selection,
                m,
                s,
                read,
                scale,
                d,
                w,
                workspace,
                remaining,
                matches
            )
        else
            prepared
    val () =
        if glyph_position_ready(status) then
            glyph_position_lookup_workspace_commit(workspace, s)
        else
            ()
    val () = glyph_position_lookup_workspace_dispose(workspace)
    val live = if glyph_position_ready(status) then count else 0
    val done =
        if glyph_position_ready(status) then
            matches
        else
            0
    prval () = fold@(run)
    prval () = fold@(p)
in
    PositionStageResult(p, status, live, done)
end

fun allocated{nb:nat}{gp:nat | gp <= nb}{c,q:nat | 4 * q <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    ids: !BufN(c),
    count: int(q),
    selection: GlyphSelection,
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    d: GlyphPositionDirection,
    capacity: GlyphPositionLookupGraphCapacity
): GlyphPositionStageResult = let
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
in
    case+ glyph_window_make(limits) of
    | ~WindowRejected(status) =>
        PositionStageResult(p, glyph_position_lookup_graph_window_status(status), 0, 0)
    | ~WindowAllocated(w) => let
            val result = execute(b, g, ids, count, selection, m, p, d, w, capacity)
            val () = glyph_window_dispose(w)
        in
            result
        end
end

fun checked{nb:nat}{gp:nat | gp <= nb}{c,q:nat | 4 * q <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    ids: !BufN(c),
    count: int(q),
    selection: GlyphSelection,
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    d: GlyphPositionDirection
): GlyphPositionStageResult = let
    val+ PositionAccumulating(run, scale) = p
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, total, filled) = entries
    var meta: GlyphRunMeta = glyph_run_meta(run)
    val capacity = glyph_position_lookup_graph_capacity(total, meta, limits)
in
    if glyph_position_ready(capacity.status) then
        allocated(b, g, ids, count, selection, m, p, d, capacity)
    else
        PositionStageResult(p, capacity.status, 0, 0)
end

fun bound{nb:nat}{gp:nat | gp <= nb}{c,q:nat | 4 * q <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    ids: !BufN(c),
    count: int(q),
    selection: GlyphSelection,
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    d: GlyphPositionDirection
): GlyphPositionStageResult = let
    val+ PositionAccumulating(run, scale) = p
    var meta: GlyphRunMeta = glyph_run_meta(run)
    val status = glyph_position_stage_check(g, m, meta)
in
    if glyph_position_ready(status) then
        checked(b, g, ids, count, selection, m, p, d)
    else
        PositionStageResult(p, status, 0, 0)
end

(* The graph was bound to the first gp bytes of its image: the one comparison of the graph application,
   after which every lookup of it is read with no comparison. *)
implement glyph_position_stage_apply(b, stage, m, p, d) = let
    val+ GlyphPositionStage(g, ids, selection, count) = stage
    val+ OtPositionGraph(gp, inner) = g
in
    if ot_position_graph_fits(b, gp) then
        bound(b, inner, ids, count, selection, m, p, d)
    else let
        val () = ot_position_graph_refused()
    in
        PositionStageResult(p, PositionReference(), 0, 0)
    end
end
