#include "data_font/glyph/substitution/glyph_substitution_schedule_internal.hats"

fun finish(
    source: GlyphRun(1),
    run: GlyphRun(1),
    result: GlyphSubstitutionCounts
): GlyphSubstitutionStageResult =
    if glyph_substitution_ready(result.status) then let
        val () = glyph_run_dispose(source)
    in
        SubStageResult(run, result.status, result.visited, result.matches)
    end else let
        val () = glyph_run_dispose(run)
    in
        SubStageResult(source, result.status, 0, 0)
    end

fun transaction{nb,im,en:nat | im <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    source: GlyphRun(1),
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    var run: GlyphRun(1) = glyph_run_clone(source)
    val result = glyph_substitution_schedule_walk(b, entries, s, m, run, w, remaining)
in
    finish(source, run, result)
end

fun allocated{nb,im,en:nat | im <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val capacity = glyph_substitution_capacity(run, limits)
in
    case+ glyph_substitution_workspace_make(limits, capacity) of
    | ~SubWorkspaceRejected(e) => SubStageResult(run, e, 0, 0)
    | ~SubWorkspaceAccepted(w0) => let
            var w: GlyphSubstitutionWorkspace = w0
            val r = transaction(b, entries, s, m, run, w, remaining)
            val () = glyph_substitution_workspace_dispose(w)
        in
            r
        end
end

(* The one logged miss of a graph applied with an image shorter than the one it is bound to: nothing is applied. *)
fun missed(run: GlyphRun(1)): GlyphSubstitutionStageResult = let
    val () = glyph_substitution_graph_refused()
in
    SubStageResult(run, GlyphPassApplied(), 0, 0)
end

fun ensure(
    limits: OtContextLimits,
    capacity: GlyphSubstitutionCapacity,
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot
): GlyphPassStatus =
    case+ slot of
    | @SubSlotReady(w) => let
            prval () = fold@(slot)
        in
            GlyphPassApplied()
        end
    | ~SubSlotEmpty() => (
            case+ glyph_substitution_workspace_make(limits, capacity) of
            | ~SubWorkspaceRejected(e) => let
                    val () = slot := SubSlotEmpty()
                in
                    e
                end
            | ~SubWorkspaceAccepted(w) => let
                    val () = slot := SubSlotReady(w)
                in
                    GlyphPassApplied()
                end
        )

fun reused{nb,im,en:nat | im <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot,
    remaining: &int >> int
): GlyphSubstitutionStageResult =
    case+ slot of
    | @SubSlotReady(w) => let
            val () = glyph_substitution_workspace_reset(w)
            val r = transaction(b, entries, s, m, run, w, remaining)
            prval () = fold@(slot)
        in
            r
        end
    | ~SubSlotEmpty() => let
            val () = slot := SubSlotEmpty()
        in
            SubStageResult(run, GlyphPassReference(), 0, 0)
        end

fun slotted{nb,im,en:nat | im <= nb}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot,
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val capacity = glyph_substitution_capacity(run, limits)
in
    if not(glyph_substitution_ready(capacity.status)) then
        SubStageResult(run, capacity.status, 0, 0)
    else let
        val status = ensure(limits, capacity, slot)
    in
        if glyph_substitution_ready(status) then
            reused(b, entries, s, m, run, slot, remaining)
        else
            SubStageResult(run, status, 0, 0)
    end
end

fun slot_made(limits: OtContextLimits): GlyphSubstitutionSlot = let
    val capacity = glyph_substitution_capacity_for(limits)
in
    if not(glyph_substitution_ready(capacity.status)) then
        SubSlotEmpty()
    else (
        case+ glyph_substitution_workspace_make(limits, capacity) of
        | ~SubWorkspaceRejected(e) => SubSlotEmpty()
        | ~SubWorkspaceAccepted(w) => SubSlotReady(w)
    )
end

implement glyph_substitution_slot_open(g) = let
    val+ OtSubstitutionGraph(image, font, glyphs, limits, entries) = g
in
    slot_made(limits)
end

implement glyph_substitution_slot_open_of(g) = let
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
in
    slot_made(limits)
end

implement glyph_substitution_slot_dispose(slot) =
    case+ slot of
    | ~SubSlotEmpty() => ()
    | ~SubSlotReady(w) => glyph_substitution_workspace_dispose(w)

(* The graph is bound to the first image bytes of its image: applied with fewer, the whole schedule is one
   logged miss. This is the one comparison of the application. *)
fun slot_bound{nb,im,en:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    image: int(im),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot,
    remaining: &int >> int
): GlyphSubstitutionStageResult =
    if ot_substitution_graph_image_fits(b, image) then
        slotted(b, limits, entries, s, m, run, slot, remaining)
    else
        missed(run)

fun allocated_bound{nb,im,en:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    image: int(im),
    limits: OtContextLimits,
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult =
    if ot_substitution_graph_image_fits(b, image) then
        allocated(b, limits, entries, s, m, run, remaining)
    else
        missed(run)

implement glyph_substitution_schedule_slot(b, g, s, m, run, slot) = let
    var remaining: int = GLYPH_WORK_BUDGET
    val+ OtSubstitutionGraph(image, font, glyphs, limits, entries) = g
    val status = glyph_substitution_schedule_check(font, glyphs, entries, s, m, run)
    val info = ot_shape_schedule_info(s)
in
    if not(glyph_substitution_ready(status)) then
        SubStageResult(run, status, 0, 0)
    else if ieq(info.count, 0) then
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    else
        slot_bound(b, image, limits, entries, s, m, run, slot, remaining)
end

(* The graph was bound to the first im bytes of its image and the caller proved im <= nb: no comparison. *)
implement glyph_substitution_schedule_slot_bound(b, g, s, m, run, slot) = let
    var remaining: int = GLYPH_WORK_BUDGET
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
    val status = glyph_substitution_schedule_check(font, glyphs, entries, s, m, run)
    val info = ot_shape_schedule_info(s)
in
    if not(glyph_substitution_ready(status)) then
        SubStageResult(run, status, 0, 0)
    else if ieq(info.count, 0) then
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    else
        slotted(b, limits, entries, s, m, run, slot, remaining)
end

implement glyph_substitution_schedule_budget(b, g, s, m, run, remaining) = let
    val+ OtSubstitutionGraph(image, font, glyphs, limits, entries) = g
    val status = glyph_substitution_schedule_check(font, glyphs, entries, s, m, run)
    val info = ot_shape_schedule_info(s)
in
    if not(glyph_substitution_ready(status)) then
        SubStageResult(run, status, 0, 0)
    else if ieq(info.count, 0) then
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    else
        allocated_bound(b, image, limits, entries, s, m, run, remaining)
end

implement glyph_substitution_schedule_apply(b, g, s, m, run) = let
    var remaining: int = GLYPH_WORK_BUDGET
in
    glyph_substitution_schedule_budget(b, g, s, m, run, remaining)
end
