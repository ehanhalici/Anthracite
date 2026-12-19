#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"

implement glyph_position_lookup_graph_stack_make(maximum) = let
    val n = airlock_pos(min(maximum, 64))
in
    GlyphPositionLookupGraphStack(
        mem_array_make_elt<GlyphPositionLookupGraphFrame>(
            i2sz(n),
            glyph_position_lookup_graph_empty()
        ),
        n,
        maximum
    )
end

(* A depth of the stack of n frames: present, with its proven row, or absent. *)
typedef Slot(n:int) = [b:bool][i:int | (b && i >= 0 && i < n) || (~b && i == 0)] @{
    present = bool(b),
    at = int(i)
}

implement glyph_position_index_below(n, index) = let
    val k = airlock_int(index)
in
    if k < 0 then ~1 else if k < n then k else ~1
end

(* A plain depth into the rows: negative or past the last frame is absent. *)
fn slot{n:nat}(n: int(n), index: int):<> Slot(n) = let
    val k = glyph_position_index_below(n, index)
in
    if k >= 0 then
        @{present = true, at = k}
    else
        @{present = false, at = 0}
end

implement glyph_position_lookup_graph_stack_get(stack, index) = let
    val+ GlyphPositionLookupGraphStack(rows, n, maximum) = stack
    val row = slot(n, index)
in
    if row.present then
        arrayptr_get_at<GlyphPositionLookupGraphFrame>(rows, i2sz(row.at))
    else
        glyph_position_lookup_graph_missing()
end

implement glyph_position_lookup_graph_stack_set(stack, index, value) = let
    val+ GlyphPositionLookupGraphStack(rows, n, maximum) = stack
    val row = slot(n, index)
in
    if row.present then let
        val () = arrayptr_set_at<GlyphPositionLookupGraphFrame>(rows, i2sz(row.at), value)
    in
        true
    end else
        false
end

implement glyph_position_lookup_graph_stack_dispose(stack) = let
    val+ ~GlyphPositionLookupGraphStack(rows, n, maximum) = stack
in
    mem_array_free(rows, i2sz(n))
end
