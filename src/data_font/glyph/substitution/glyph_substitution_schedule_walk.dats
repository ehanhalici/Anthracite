#include "data_font/glyph/substitution/glyph_substitution_schedule_internal.hats"

(* The row of the step with left still to take is count - left: the schedule is read in order, and a
   finished walk has visited every row. *)
fun walk{nb:nat}{q,l:nat | l <= q}{gm:nat | gm <= nb} .<l>. (
    left: int(l),
    count: int(q),
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, q),
    m: !GlyphMetadataOf(gm),
    run: &GlyphRun(1) >> GlyphRun(1),
    w: &GlyphSubstitutionWorkspace >> GlyphSubstitutionWorkspace,
    matches: int,
    remaining: &int >> int
): GlyphSubstitutionCounts =
    if left = 0 then
        @{status = GlyphPassApplied(), visited = count, matches = matches}
    else let
        val row = ot_shape_schedule_at(s, count - left)
        val result = glyph_substitution_walk(
            b,
            g,
            m,
            run,
            row.lookup,
            @{selection = row.selection, alternate = 1},
            w,
            remaining
        )
    in
        case+ result.status of
        | GlyphPassApplied() =>
            walk(left - 1, count, b, g, s, m, run, w, iadd(matches, result.matches), remaining)
        | GlyphPassDomain() => @{status = result.status, visited = 0, matches = 0}
        | GlyphPassReference() => @{status = result.status, visited = 0, matches = 0}
        | GlyphPassCapacity() => @{status = result.status, visited = 0, matches = 0}
    end

implement glyph_substitution_schedule_walk(b, g, s, m, run, w, remaining) = let
    val count = ot_shape_schedule_count(s)
in
    walk(count, count, b, g, s, m, run, w, 0, remaining)
end
