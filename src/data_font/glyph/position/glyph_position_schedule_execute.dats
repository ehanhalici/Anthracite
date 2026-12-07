#include "data_font/glyph/position/glyph_position_schedule_internal.hats"
#include "foundation/arith_strict.hats"

(* The positioned run is updated in place: its boxes are kept, not unboxed and rebuilt. *)
implement glyph_position_schedule_execute(b, g, schedule, m, p, d, w, capacity) = let
    var q: GlyphPositioned(0) = p
    val+ @PositionAccumulating(run, scale) = q
    val+ @GlyphRun(phase, meta, s) = run
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, total, filled) = entries
    val workspace =
        glyph_position_lookup_workspace_make(glyph_storage_count(s), meta.used, total, capacity)
    var matches: int = 0
    and remaining: int = isub(GLYPH_WORK_BUDGET, imul(meta.live, iadd(total, 1)))
    val prepared = glyph_position_lookup_workspace_prepare(
        b,
        g,
        m,
        s,
        meta,
        @{kind = GlyphAll(), mask = 0u},
        workspace
    )
    val status =
        if glyph_position_ready(prepared) then
            glyph_position_schedule_walk(
                b,
                g,
                schedule,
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
        else
            prepared
    val () =
        if glyph_position_ready(status) then
            glyph_position_lookup_workspace_commit(workspace, s)
        else
            ()
    val () = glyph_position_lookup_workspace_dispose(workspace)
    prval () = fold@(run)
    prval () = fold@(q)
in
    PositionStageResult(
        q,
        status,
        if glyph_position_ready(status) then
            ot_shape_schedule_count(schedule)
        else
            0,
        if glyph_position_ready(status) then
            matches
        else
            0
    )
end
