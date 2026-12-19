#include "data_font/glyph/substitution/glyph_substitution_schedule_internal.hats"

(* The row of the step with left still to take is count - left: the schedule is read in order, and a
   finished walk has visited every row. *)
fun walk{nb,im,en:nat | im <= nb}{q,l:nat | l <= q}{gm:nat | gm <= nb} .<l>. (
    left: int(l),
    count: int(q),
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, en, en),
    s: !OtShapeSchedule(1, q),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    matches: Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionCounts =
    if left = 0 then
        @{status = GlyphPassApplied(), visited = count, matches = matches}
    else let
        val row = ot_shape_schedule_at(s, count - left)
        val result = glyph_substitution_walk(
            b,
            entries,
            m,
            run,
            row.lookup,
            @{selection = row.selection, alternate = 1},
            w,
            remaining
        )
    in
        case+ result.status of
        | GlyphPassApplied() => walk(
                left - 1,
                count,
                b,
                entries,
                s,
                m,
                run,
                w,
                glyph_count_sum(matches, result.matches),
                remaining
            )
        | GlyphPassDomain() => @{status = result.status, visited = 0, matches = 0}
        | GlyphPassReference() => @{status = result.status, visited = 0, matches = 0}
        | GlyphPassCapacity() => @{status = result.status, visited = 0, matches = 0}
    end

implement glyph_substitution_schedule_walk(b, entries, s, m, run, w, remaining) = let
    val count = ot_shape_schedule_count(s)
in
    walk(count, count, b, entries, s, m, run, w, 0, remaining)
end
