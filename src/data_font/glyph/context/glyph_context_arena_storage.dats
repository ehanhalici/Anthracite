#include "data_font/glyph/context/glyph_context_arena_internal.hats"

fun missing(): GlyphContextRow = @{found = false, value = ~1, next = ~1}

(* A maximum outside 0..limit leaves a zero-slot arena: glyph_context_arena_append then answers
   GlyphPassCapacity for every slot, so the caller sees the refusal. *)
implement glyph_context_arena_make(maximum) = let
    val allowed = not(ilt(maximum, 0) orelse igt(maximum, GLYPH_ALLOCATION_BYTES_LIMIT / 16))
    val slots = if allowed then maximum else 0
in
    GlyphContextArena(buf_index_open(buf_make(imul(imin(slots, 64), 8))), 0, slots)
end

implement glyph_context_arena_dispose(arena) = let
    val+ ~GlyphContextArena(rows, used, maximum) = arena
in
    bufn_free(rows)
end

(* In place: the arena keeps its box and rows; only the used count and row length go back to 0. *)
implement glyph_context_arena_reset(arena) = let
    val+ @GlyphContextArena(rows, used, maximum) = arena
    val () = bufn_set_len(rows, 0)
    val () = used := 0
    prval () = fold@(arena)
in
    ()
end

implement glyph_context_arena_valid(arena, id) = let
    val+ GlyphContextArena(rows, used, maximum) = arena
in
    id >= 0 andalso id < used
end

(* A slot id below the row count addresses its two words: 8*id + 8 <= 8*used <= capacity. *)
implement glyph_context_arena_row(arena, id) = let
    val+ GlyphContextArena(rows, used, maximum) = arena
in
    if id >= 0 then (
        if id < used then let
            val value = bufn_get32(rows, id + id)
            val next = bufn_get32(rows, id + id + 1)
        in
            @{found = true, value = value, next = next}
        end else
            missing()
    ) else
        missing()
end

implement glyph_context_arena_link(arena, id, next) = let
    val+ GlyphContextArena(rows, used, maximum) = arena
    val reachable = next = ~1 orelse (next >= 0 andalso next < used)
in
    if id >= 0 then (
        if id < used then (
            if reachable then let
                val () = bufn_set32(rows, id + id + 1, next)
            in
                true
            end else
                false
        ) else
            false
    ) else
        false
end
