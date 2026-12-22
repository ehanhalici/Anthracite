#include "data_font/glyph/substitution/glyph_substitution_schedule_internal.hats"
#include "./../../../support/test_compare.hats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/shape/ot_shape_work.sats"
staload "font/glyph/substitution/glyph_substitution_apply_contracts.sats"

fun slotted{nb,im:nat | im <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    s: !OtShapeSchedule(1, n),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &WorkLeft >> WorkLeft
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
    remaining: &WorkLeft >> WorkLeft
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
    var remaining: WorkLeft = GLYPH_WORK_BUDGET
in
    substitution_test_schedule_budget(b, g, s, m, run, remaining)
end

fun one_row{im:nat}(
    g: !OtSubstitutionGraphOf(im),
    lookup: int,
    selection: GlyphSelection
): OtShapeSchedule(1, 1) = let
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
    val s = ot_shape_schedule_make{1}(1, font, glyphs)
    val _ = ot_shape_schedule_set(
        s,
        0,
        @{lookup = ot_fixture_glyph(lookup), stage = ShapeStandard(), selection = selection}
    )
in
    s
end

fun walk_finish(
    source: GlyphRun(1),
    run: GlyphRun(1),
    counts: GlyphSubstitutionCounts
): GlyphPassResult(1) =
    if glyph_substitution_ready(counts.status) then let
        val () = glyph_run_dispose(source)
    in
        GlyphPassResult(run, counts.status, counts.visited, counts.matches)
    end else let
        val () = glyph_run_dispose(run)
    in
        GlyphPassResult(source, counts.status, 0, 0)
    end

(* The walk of one lookup with no schedule around it: it answers the nodes it visits. The font, the glyph count
   and the header of the lookup are the checks of the schedule, not of the walk. *)
fun walk_lookup{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    m: !GlyphMetadataOf(gm),
    source: GlyphRun(1),
    lookup: int,
    options: GlyphSubstitutionOptions,
    remaining: &WorkLeft >> WorkLeft
): GlyphPassResult(1) = let
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
in
    case+ glyph_substitution_workspace_make(limits, glyph_substitution_capacity(source, limits)) of
    | ~SubWorkspaceRejected(e) => GlyphPassResult(source, e, 0, 0)
    | ~SubWorkspaceAccepted(made) => let
            var w: GlyphSubstitutionWorkspace = made
            var run: GlyphRun(1) = glyph_run_clone(source)
            val counts = glyph_substitution_walk(
                b,
                entries,
                m,
                run,
                ot_fixture_glyph(lookup),
                options,
                w,
                remaining
            )
            val () = glyph_substitution_workspace_dispose(w)
        in
            walk_finish(source, run, counts)
        end
end

fun walked{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    m: !GlyphMetadataOf(gm),
    source: !GlyphRun(1),
    lookup: int,
    selection: GlyphSelection
): Nat = let
    var remaining: WorkLeft = GLYPH_WORK_BUDGET
    val+ ~GlyphPassResult(run, status, nodes, matches) = walk_lookup(
        b,
        g,
        m,
        glyph_run_clone(source),
        lookup,
        @{selection = selection, alternate = 1},
        remaining
    )
    val () = glyph_run_dispose(run)
in
    nodes
end

fun walked_in{nb:nat}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    source: !GlyphRun(1),
    lookup: int,
    selection: GlyphSelection
): Nat = let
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
): Nat = let
    val () = buf_index_borrow(b)
    val count = walked_in(b, g, m, source, lookup, selection)
    val () = buf_unindex_borrow(b)
in
    count
end

implement substitution_test_lookup_budget(b, g, m, run, lookup, selection, remaining) = let
    val nodes = visited(b, g, m, run, lookup, selection)
    val+ OtSubstitutionGraph(bytes, graph) = g
    val s = one_row(graph, lookup, selection)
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
    var remaining: WorkLeft = GLYPH_WORK_BUDGET
in
    substitution_test_lookup_budget(b, g, m, run, lookup, selection, remaining)
end

fun scheduled_entry{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraphOf(im),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection,
    remaining: &WorkLeft >> WorkLeft
): GlyphPassResult(1) = let
    val nodes = walked(b, g, m, run, 0, selection)
    val s = one_row(g, 0, selection)
    val+ ~SubStageResult(run, status, rows, matches) = slotted(b, g, s, m, run, remaining)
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

fun entry_lend{im:nat}(
    font: FaceId,
    glyphs: OtGlyphCount,
    entry: &OtSubstitutionGraphEntryOf(im) >> _
): OtSubstitutionGraphOf(im) = let
    val limits = ot_substitution_graph_limits(
        @{back = 0, input = 1, look = 0},
        ot_substitution_graph_entry_limits(entry)
    )
    val rows = list_vt_cons(entry, list_vt_nil())
    val () = entry := SubstitutionGraphVacant()
in
    OtSubstitutionGraphAt(font, glyphs, limits, ot_substitution_graph_entries_make(rows, 1))
end

fun entry_return{im:nat}(
    g: OtSubstitutionGraphOf(im),
    entry: &OtSubstitutionGraphEntryOf(im) >> _
): void = let
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
    val+ OtSubstitutionGraphEntries(pf, gc | rows, n, filled) = entries
    val () =
        if n > 0 then
            array_exch_at<OtSubstitutionGraphEntryOf(im)>(!rows, i2sz(0), entry)
        else
            ()
in
    ot_substitution_graph_dispose_of(g)
end

implement substitution_test_entry(b, entry, glyphs, m, run, options, remaining) = let
    val meta = glyph_run_meta(run)
    val g = entry_lend(meta.font, glyphs, entry)
    val result = (
        if ieq(options.alternate, 1) then
            scheduled_entry(b, g, m, run, options.selection, remaining)
        else
            walk_lookup(b, g, m, run, 0, options, remaining)
    ): GlyphPassResult(1)
    val () = entry_return(g, entry)
in
    result
end
