#include "data_font/glyph/context/glyph_context_arena_internal.hats"
#include "mem_array.hats"

fn missing():<> GlyphContextRow = @{found = false, value = ~1, next = ~1}

(* A maximum past the limit leaves a zero-slot arena: glyph_context_arena_append then answers
   GlyphPassCapacity for every slot, so the caller sees the refusal. *)
implement glyph_context_arena_make(maximum) = let
    val slots = (
        if maximum > GLYPH_ALLOCATION_BYTES_LIMIT / 16 then
            0
        else
            maximum
    ): [s:nat | s <= GLYPH_CONTEXT_SLOTS_MAX] int(s)
    val first = min(slots, 64)
in
    GlyphContextArena(
        mem_array_make_elt<GlyphContextCell>(i2sz(first), glyph_context_cell_empty()),
        0,
        first,
        slots
    )
end

implement glyph_context_arena_dispose(arena) = let
    val+ ~GlyphContextArena(cells, used, capacity, maximum) = arena
in
    mem_array_free(cells, i2sz(capacity))
end

(* In place: the arena keeps its box and slots; only the used count goes back to 0. *)
implement glyph_context_arena_reset(arena) = let
    val+ @GlyphContextArena(cells, used, capacity, maximum) = arena
    val () = used := 0
    prval () = fold@(arena)
in
    ()
end

implement glyph_context_arena_valid(arena, id) = let
    val+ GlyphContextArena(cells, used, capacity, maximum) = arena
in
    id >= 0 andalso id < used
end

implement glyph_context_arena_row(arena, id) = let
    val+ GlyphContextArena(cells, used, capacity, maximum) = arena
in
    if id < 0 then
        missing()
    else if id < used then let
        val cell = arrayptr_get_at<GlyphContextCell>(cells, i2sz(id))
        val value = cell.value
        and next = cell.next
    in
        @{found = true, value = value, next = next}
    end else
        missing()
end

implement glyph_context_arena_link(arena, id, next) = let
    val+ GlyphContextArena(cells, used, capacity, maximum) = arena
in
    if id < 0 then
        false
    else if id >= used then
        false
    else if next < ~1 then
        false
    else if next < used then let
        val cell = arrayptr_get_at<GlyphContextCell>(cells, i2sz(id))
        val () =
            arrayptr_set_at<GlyphContextCell>(cells, i2sz(id), @{value = cell.value, next = next})
    in
        true
    end else
        false
end
