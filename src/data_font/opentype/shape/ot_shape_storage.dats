#include "data_font/opentype/shape/ot_shape_internal.hats"
staload "mem.sats"
#include "mem_array.hats"

implement ot_shape_schedule_make(count, font, glyphs) = let
    val n = count
    val empty: OtShapeLookup = @{
        lookup = 0,
        stage = ShapeVariation(),
        selection = @{kind = GlyphAll(), mask = 0u}
    }
    val rows = mem_array_make_elt<OtShapeLookup>(i2sz(n), empty)
in
    OtShapeSchedule(rows, n, @{font = font, glyphs = glyphs, count = count})
end

implement ot_shape_schedule_info(s) = let
    val+ OtShapeSchedule(rows, n, info) = s
in
    info
end

implement ot_shape_schedule_count(s) = let
    val+ OtShapeSchedule(rows, n, info) = s
in
    n
end

implement ot_shape_schedule_at(s, index) = let
    val+ OtShapeSchedule(rows, n, info) = s
in
    arrayptr_get_at<OtShapeLookup>(rows, index)
end

implement ot_shape_schedule_set(s, index, row) = let
    val+ OtShapeSchedule(rows, n, info) = s
    val i = airlock_int(index)
in
    if i >= 0 then (
        if i < n then let
            val () = arrayptr_set_at<OtShapeLookup>(rows, i, row)
        in
            true
        end else
            false
    ) else
        false
end

implement ot_shape_schedule_dispose(s) = let
    val+ ~OtShapeSchedule(rows, n, info) = s
in
    mem_array_free(rows, i2sz(n))
end
