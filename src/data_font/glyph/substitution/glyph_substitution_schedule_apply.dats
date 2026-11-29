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

fun transaction{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    source: GlyphRun(1),
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    var run: GlyphRun(1) = glyph_run_clone(source)
    val result = glyph_substitution_schedule_walk(b, g, s, m, run, w, remaining)
in
    finish(source, run, result)
end

fun allocated{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
    val capacity = glyph_substitution_capacity(run, limits)
in
    case+ glyph_substitution_workspace_make(limits, capacity) of
    | ~SubWorkspaceRejected(e) => SubStageResult(run, e, 0, 0)
    | ~SubWorkspaceAccepted(w0) => let
            var w: GlyphSubstitutionWorkspace = w0
            val r = transaction(b, g, s, m, run, w, remaining)
            val () = glyph_substitution_workspace_dispose(w)
        in
            r
        end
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

fun reused{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot,
    remaining: &int >> int
): GlyphSubstitutionStageResult =
    case+ slot of
    | @SubSlotReady(w) => let
            val () = glyph_substitution_workspace_reset(w)
            val r = transaction(b, g, s, m, run, w, remaining)
            prval () = fold@(slot)
        in
            r
        end
    | ~SubSlotEmpty() => let
            val () = slot := SubSlotEmpty()
        in
            SubStageResult(run, GlyphPassReference(), 0, 0)
        end

fun slotted{nb:nat}{sq:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot,
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
    val capacity = glyph_substitution_capacity(run, limits)
in
    if not(glyph_substitution_ready(capacity.status)) then
        SubStageResult(run, capacity.status, 0, 0)
    else let
        val status = ensure(limits, capacity, slot)
    in
        if glyph_substitution_ready(status) then
            reused(b, g, s, m, run, slot, remaining)
        else
            SubStageResult(run, status, 0, 0)
    end
end

implement glyph_substitution_slot_open(g) = let
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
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

implement glyph_substitution_slot_dispose(slot) =
    case+ slot of
    | ~SubSlotEmpty() => ()
    | ~SubSlotReady(w) => glyph_substitution_workspace_dispose(w)

implement glyph_substitution_schedule_slot(b, g, s, m, run, slot) = let
    var remaining: int = GLYPH_WORK_BUDGET
    val status = glyph_substitution_schedule_check(g, s, m, run)
    val info = ot_shape_schedule_info(s)
in
    if not(glyph_substitution_ready(status)) then
        SubStageResult(run, status, 0, 0)
    else if ieq(info.count, 0) then
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    else
        slotted(b, g, s, m, run, slot, remaining)
end

implement glyph_substitution_schedule_budget(b, g, s, m, run, remaining) = let
    val status = glyph_substitution_schedule_check(g, s, m, run)
    val info = ot_shape_schedule_info(s)
in
    if not(glyph_substitution_ready(status)) then
        SubStageResult(run, status, 0, 0)
    else if ieq(info.count, 0) then
        SubStageResult(run, GlyphPassApplied(), 0, 0)
    else
        allocated(b, g, s, m, run, remaining)
end

implement glyph_substitution_schedule_apply(b, g, s, m, run) = let
    var remaining: int = GLYPH_WORK_BUDGET
in
    glyph_substitution_schedule_budget(b, g, s, m, run, remaining)
end
