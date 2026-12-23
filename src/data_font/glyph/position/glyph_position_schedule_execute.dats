#include "data_font/glyph/position/glyph_position_schedule_internal.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"

(* The work the budget keeps once every live node has walked every row of the lookup graph (and once
   more for the graph itself): a cost past the budget leaves none. *)
fn work_after{l,t:nat | l <= SZ_MAX; t <= SZ_MAX}(live: int(l), rows: int(t)):<> WorkLeft = let
    val a = g1int2int_int_llint(live)
    val b = llint_add(g1int2int_int_llint(rows), 1LL)
    prval pf = mul_make{l,t + 1}()
    prval () = arith_mul_nat_bound{SZ_MAX,SZ_MAX + 1}(pf)
    val cost = llint_mul(a, b)
in
    if cost < 268435456LL then
        int_of_llint(llint_sub(268435456LL, cost))
    else
        0
end

(* The positioned run is updated in place: its boxes are kept, not unboxed and rebuilt. *)
implement glyph_position_schedule_execute(b, g, schedule, m, p, d, w, capacity) = let
    var q: GlyphPositioned(0) = p
    val+ @PositionAccumulating(run, scale) = q
    val+ @GlyphRun(phase, meta, s) = run
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, total, filled) = entries
    val workspace =
        glyph_position_lookup_workspace_make(glyph_storage_count(s), meta.used, total, capacity)
    var matches: Sz = 0
    and remaining: WorkLeft = work_after(meta.live, total)
    val prepared = glyph_position_lookup_workspace_prepare(
        b,
        g,
        m,
        s,
        meta,
        @{kind = GlyphAll(), mask = 0u},
        workspace
    )
    val status = (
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
    ): GlyphPositionStatus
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
