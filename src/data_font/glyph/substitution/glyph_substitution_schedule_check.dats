#include "data_font/glyph/substitution/glyph_substitution_schedule_internal.hats"

(* The row of the step with left still to take is count - left: the schedule is read in order. *)
fun ids{q,l:nat | l <= q} .<l>. (
    left: int(l),
    s: !OtShapeSchedule(1, q),
    count: int(q),
    total: int
): bool =
    if left = 0 then
        true
    else let
        val row = ot_shape_schedule_at(s, count - left)
    in
        if ilt(row.lookup, 0) orelse ige(row.lookup, total) then
            false
        else
            ids(left - 1, s, count, total)
    end

implement glyph_substitution_schedule_check(g, s, m, run) = let
    val+ OtSubstitutionGraph(font, glyphs, limits, entries) = g
    val+ OtSubstitutionGraphEntries(pf, gc | rows, total, loaded) = entries
    val info = ot_shape_schedule_info(s)
    val count = ot_shape_schedule_count(s)
in
    if ine(info.font, font) orelse ine(info.glyphs, glyphs) then
        GlyphPassDomain()
    else if not(ids(count, s, count, total)) then
        GlyphPassReference()
    else
        glyph_substitution_validate_graph(g, m, run)
end
