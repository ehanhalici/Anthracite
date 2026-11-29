staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"

fun glyph_context_arena_append(
    arena: &GlyphContextArena >> GlyphContextArena,
    node: int,
    remaining: &int >> int
): GlyphContextSlot
fun glyph_context_arena_valid(arena: !GlyphContextArena, id: int): bool
fun glyph_context_arena_row(arena: !GlyphContextArena, id: int): GlyphContextRow
(* Linking two slots answers false when either id is not a slot (next may be ~1). *)
fun glyph_context_arena_link(arena: !GlyphContextArena, id: int, next: int): bool
fun glyph_context_chain_push(
    arena: !GlyphContextArena,
    chain: GlyphContextChain,
    id: int
): GlyphContextChainRead
fun glyph_context_chain_join(arena: !GlyphContextArena, previous: int, next: int): bool
fun glyph_context_arena_insert(
    arena: &GlyphContextArena >> GlyphContextArena,
    insertion: GlyphContextInsertion,
    remaining: &int >> int
): GlyphContextChainRead
