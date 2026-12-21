#include "data_font/glyph/position/glyph_position_schedule_internal.hats"
#include "foundation/arith_strict.hats"

(* Reads the schedule row count - left, which is below the count while a row is left to walk. A walk that returns
   ready has visited every row. *)
fun walk{nb:nat}{gp:nat | gp <= nb}{n,q,f:nat | f <= q}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    count: int(q),
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    schedule: !OtShapeSchedule(2, q),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    d: GlyphPositionDirection,
    w: !GlyphContextWindow,
    workspace: !GlyphPositionLookupWorkspace(n),
    remaining: &WorkLeft >> WorkLeft,
    matches: &Sz >> Sz
):<1> GlyphPositionStatus =
    if left = 0 then
        PositionReady()
    else let
        val row = ot_shape_schedule_at(schedule, count - left)
        val status = glyph_position_lookup_workspace_walk(
            b,
            g,
            m,
            s,
            meta,
            scale,
            row.selection,
            d,
            row.lookup,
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
                count,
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
    end

implement glyph_position_schedule_walk(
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
) = let
    val count = ot_shape_schedule_count(schedule)
in
    walk(count, count, b, g, schedule, m, s, meta, scale, d, w, workspace, remaining, matches)
end
