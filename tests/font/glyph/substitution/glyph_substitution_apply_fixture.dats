#include "data_font/glyph/substitution/glyph_substitution_schedule_internal.hats"
staload "data_font/opentype/shape/ot_shape_work.sats"
staload "font/glyph/substitution/glyph_substitution_apply_contracts.sats"

fun slotted{nb,im:nat | im <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    s: !OtShapeSchedule(1, n),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    var slot: GlyphSubstitutionSlot = glyph_substitution_slot_open_of(g)
    val result = glyph_substitution_schedule_slot_budget(b, g, s, m, run, slot, remaining)
    val () = glyph_substitution_slot_dispose(slot)
in
    result
end

(* The metadata is retargeted to the image it is read with: a test may parse them from different ones. *)
fun scheduled{nb:nat}{n:nat}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, n),
    m: !GlyphMetadata,
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val size = bufn_capacity(b)
    val+ OtSubstitutionGraph(bytes, graph) = g
    val+ GlyphMetadataBox(metadata) = m
in
    if bytes > size then
        SubStageResult(run, GlyphPassReference(), 0, 0)
    else if glyph_metadata_image(metadata) = size then
        slotted(b, graph, s, metadata, run, remaining)
    else let
        val moved = glyph_metadata_retarget(size, metadata)
        val result = slotted(b, graph, s, moved, run, remaining)
        val () = glyph_metadata_dispose_of(moved)
    in
        result
    end
end

implement substitution_test_schedule_budget(b, g, s, m, run, remaining) = let
    val () = buf_index_borrow(b)
    val result = scheduled(b, g, s, m, run, remaining)
    val () = buf_unindex_borrow(b)
in
    result
end

implement substitution_test_schedule(b, g, s, m, run) = let
    var remaining: int = GLYPH_WORK_BUDGET
in
    substitution_test_schedule_budget(b, g, s, m, run, remaining)
end

fun one_row(
    g: !OtSubstitutionGraph,
    lookup: int,
    selection: GlyphSelection
): OtShapeSchedule(1, 1) = let
    val+ OtSubstitutionGraph(bytes, graph) = g
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = graph
    val s = ot_shape_schedule_make{1}(1, font, glyphs)
    val _ = ot_shape_schedule_set(
        s,
        0,
        @{lookup = lookup, stage = ShapeStandard(), selection = selection}
    )
in
    s
end

fun walked{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    m: !GlyphMetadataOf(gm),
    source: !GlyphRun(1),
    lookup: int,
    selection: GlyphSelection
): int = let
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
in
    case+ glyph_substitution_workspace_make(limits, glyph_substitution_capacity(source, limits)) of
    | ~SubWorkspaceRejected(e) => 0
    | ~SubWorkspaceAccepted(made) => let
            var w: GlyphSubstitutionWorkspace = made
            var run: GlyphRun(1) = glyph_run_clone(source)
            var remaining: int = GLYPH_WORK_BUDGET
            val counts = glyph_substitution_walk(
                b,
                entries,
                m,
                run,
                lookup,
                @{selection = selection, alternate = 1},
                w,
                remaining
            )
            val () = glyph_run_dispose(run)
            and () = glyph_substitution_workspace_dispose(w)
        in
            counts.visited
        end
end

fun walked_in{nb:nat}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    source: !GlyphRun(1),
    lookup: int,
    selection: GlyphSelection
): int = let
    val size = bufn_capacity(b)
    val+ OtSubstitutionGraph(bytes, graph) = g
    val+ GlyphMetadataBox(metadata) = m
in
    if bytes > size then
        0
    else let
        val moved = glyph_metadata_retarget(size, metadata)
        val count = walked(b, graph, moved, source, lookup, selection)
        val () = glyph_metadata_dispose_of(moved)
    in
        count
    end
end

(* The nodes the walk of the lookup visits. A schedule counts its rows and not their nodes, so the same walk is
   asked on a copy of the run. *)
fun visited(
    b: !Buf,
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    source: !GlyphRun(1),
    lookup: int,
    selection: GlyphSelection
): int = let
    val () = buf_index_borrow(b)
    val count = walked_in(b, g, m, source, lookup, selection)
    val () = buf_unindex_borrow(b)
in
    count
end

implement substitution_test_lookup_budget(b, g, m, run, lookup, selection, remaining) = let
    val nodes = visited(b, g, m, run, lookup, selection)
    val s = one_row(g, lookup, selection)
    val+ ~SubStageResult(run, status, rows, matches) =
        substitution_test_schedule_budget(b, g, s, m, run, remaining)
    val () = ot_shape_schedule_dispose(s)
in
    GlyphPassResult(
        run,
        status,
        if glyph_substitution_ready(status) then
            nodes
        else
            rows,
        matches
    )
end

implement substitution_test_lookup(b, g, m, run, lookup, selection) = let
    var remaining: int = GLYPH_WORK_BUDGET
in
    substitution_test_lookup_budget(b, g, m, run, lookup, selection, remaining)
end
