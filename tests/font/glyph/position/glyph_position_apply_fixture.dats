#include "data_font/glyph/position/glyph_position_schedule_internal.hats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/shape/ot_shape_work.sats"
staload "font/glyph/position/glyph_position_contracts.sats"

(* The metadata is retargeted to the image it is read with: a test may parse them from different ones. *)
fun scheduled{nb:nat}{n:nat}(
    b: !BufN(nb),
    g: !OtPositionGraph,
    s: !OtShapeSchedule(2, n),
    m: !GlyphMetadata,
    p: GlyphPositioned(0),
    d: GlyphPositionDirection
): GlyphPositionStageResult = let
    val size = bufn_capacity(b)
    val+ OtPositionGraph(bytes, graph) = g
    val+ GlyphMetadataBox(metadata) = m
in
    if bytes > size then
        PositionStageResult(p, PositionReference(), 0, 0)
    else if glyph_metadata_image(metadata) = size then
        glyph_position_schedule_apply_bound(b, graph, s, metadata, p, d)
    else let
        val moved = glyph_metadata_retarget(size, metadata)
        val result = glyph_position_schedule_apply_bound(b, graph, s, moved, p, d)
        val () = glyph_metadata_dispose_of(moved)
    in
        result
    end
end

implement position_test_schedule(b, g, s, m, p, direction) = let
    val () = buf_index_borrow(b)
    val result = scheduled(b, g, s, m, p, direction)
    val () = buf_unindex_borrow(b)
in
    result
end

fun one_row(g: !OtPositionGraph, lookup: int): OtShapeSchedule(2, 1) = let
    val+ OtPositionGraph(bytes, graph) = g
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = graph
    val s = ot_shape_schedule_make{2}(1, font, glyphs)
    val _ = ot_shape_schedule_set(
        s,
        0,
        @{
            lookup = ot_fixture_glyph(lookup),
            stage = ShapePositioning(),
            selection = @{kind = GlyphAll(), mask = 0u}
        }
    )
in
    s
end

fun run_live(p: !GlyphPositioned(0)): int = let
    val+ PositionAccumulating(run, scale) = p
    val meta = glyph_run_meta(run)
in
    meta.live
end

implement position_test_lookup(b, g, m, p, lookup, direction) = let
    val s = one_row(g, lookup)
    val+ ~PositionStageResult(p, status, rows, matches) =
        position_test_schedule(b, g, s, m, p, direction)
    val () = ot_shape_schedule_dispose(s)
    val live =
        if glyph_position_ready(status) then
            run_live(p)
        else
            0
in
    GlyphPositionResult(p, status, live, matches)
end

fun masked_walk{nb:nat}{gp:nat | gp <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    p: GlyphPositioned(0),
    lookup: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    w: !GlyphContextWindow
): GlyphPositionResult = let
    val+ @PositionAccumulating(run, scale) = p
    val+ @GlyphRun(phase, meta, s) = run
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, total, filled) = entries
    val capacity = glyph_position_lookup_graph_capacity(total, meta, limits)
    val workspace =
        glyph_position_lookup_workspace_make(glyph_storage_count(s), meta.used, total, capacity)
    var matches: int = 0
    and remaining: WorkLeft = GLYPH_WORK_BUDGET
    val prepared = glyph_position_lookup_workspace_prepare(b, g, m, s, meta, selection, workspace)
    val status = (
        if glyph_position_ready(prepared) then
            glyph_position_lookup_workspace_walk(
                b,
                g,
                m,
                s,
                meta,
                scale,
                selection,
                d,
                ot_fixture_glyph(lookup),
                w,
                workspace,
                remaining,
                matches
            )
        else
            prepared
    ): GlyphPositionStatus
    val () =
        if glyph_position_ready(status) then
            glyph_position_lookup_workspace_commit(workspace, s)
        else
            ()
    val () = glyph_position_lookup_workspace_dispose(workspace)
    val live = meta.live
    prval () = fold@(run)
    prval () = fold@(p)
in
    GlyphPositionResult(p, status, live, matches)
end

fun masked{nb:nat}(
    b: !BufN(nb),
    g: !OtPositionGraph,
    m: !GlyphMetadata,
    p: GlyphPositioned(0),
    lookup: int,
    mask: uint,
    d: GlyphPositionDirection
): GlyphPositionResult = let
    val size = bufn_capacity(b)
    val+ OtPositionGraph(bytes, graph) = g
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = graph
    val+ GlyphMetadataBox(metadata) = m
in
    if bytes > size then
        GlyphPositionResult(p, PositionReference(), 0, 0)
    else
        case+ glyph_window_make(limits) of
        | ~WindowRejected(status) => GlyphPositionResult(p, PositionCapacity(), 0, 0)
        | ~WindowAllocated(w) => let
                val moved = glyph_metadata_retarget(size, metadata)
                val selection: GlyphSelection = @{kind = GlyphMasked(), mask = mask}
                val result = masked_walk(b, graph, moved, p, lookup, selection, d, w)
                val () = glyph_metadata_dispose_of(moved)
                and () = glyph_window_dispose(w)
            in
                result
            end
end

implement position_test_masked_lookup(b, g, m, p, lookup, mask, direction) = let
    val () = buf_index_borrow(b)
    val result = masked(b, g, m, p, lookup, mask, direction)
    val () = buf_unindex_borrow(b)
in
    result
end
