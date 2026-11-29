#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"

implement glyph_position_lookup_graph_stack_make(maximum) = let
    val n = airlock_pos(imin(maximum, 64))
in
    GlyphPositionLookupGraphStack(
        arrayptr_make_elt<GlyphPositionLookupGraphFrame>(
            i2sz(n),
            glyph_position_lookup_graph_empty()
        ),
        n,
        maximum
    )
end

implement glyph_position_lookup_graph_stack_get(stack, index) = let
    val+ GlyphPositionLookupGraphStack(rows, n, maximum) = stack
    val k = airlock_int(index)
in
    if k < 0 then
        @{found = false, frame = glyph_position_lookup_graph_empty()}
    else if k < n then
        @{found = true, frame = arrayptr_get_at<GlyphPositionLookupGraphFrame>(rows, i2sz(k))}
    else
        @{found = false, frame = glyph_position_lookup_graph_empty()}
end

implement glyph_position_lookup_graph_stack_set(stack, index, value) = let
    val+ GlyphPositionLookupGraphStack(rows, n, maximum) = stack
    val k = airlock_int(index)
in
    if k < 0 then
        false
    else if k < n then let
        val () = arrayptr_set_at<GlyphPositionLookupGraphFrame>(rows, i2sz(k), value)
    in
        true
    end else
        false
end

implement glyph_position_lookup_graph_stack_dispose(stack) = let
    val+ ~GlyphPositionLookupGraphStack(rows, n, maximum) = stack
in
    arrayptr_free(rows)
end
