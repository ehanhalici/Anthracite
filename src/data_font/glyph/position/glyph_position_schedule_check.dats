#include "data_font/glyph/position/glyph_position_schedule_internal.hats"
#include "foundation/arith_strict.hats"

fn global(selection: GlyphSelection):<> bool =
    case+ selection.kind of
    | GlyphAll() => true
    | GlyphMasked() => false

(* Reads the schedule row count - left, which is below the count while a row is left to check. *)
fun rows{q,n:nat | n <= q} .<n>. (
    left: int(n),
    count: int(q),
    s: !OtShapeSchedule(2, q),
    total: int
):<1> bool =
    if left = 0 then
        true
    else let
        val row = ot_shape_schedule_at(s, count - left)
    in
        if not(global(row.selection)) orelse ilt(row.lookup, 0) orelse ige(row.lookup, total) then
            false
        else
            rows(left - 1, count, s, total)
    end

implement glyph_position_schedule_check(g, s, m, meta) = let
    val+ OtPositionGraphAt(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | data, total, loaded) = entries
    val info = ot_shape_schedule_info(s)
    val count = ot_shape_schedule_count(s)
in
    if ine(info.font, font) orelse ine(info.glyphs, glyphs) then
        PositionDomain()
    else if not(rows(count, count, s, total)) then
        PositionReference()
    else
        glyph_position_lookup_graph_validate(g, m, meta)
end
