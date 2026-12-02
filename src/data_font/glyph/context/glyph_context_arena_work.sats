staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"

fun glyph_context_arena_append(
    arena: &GlyphContextArena >> GlyphContextArena,
    node: int,
    remaining: &int >> int
): GlyphContextSlot
fun glyph_context_arena_valid{i:int}(arena: !GlyphContextArena, id: int(i)): bool
fun glyph_context_arena_row{i:int}(arena: !GlyphContextArena, id: int(i)): GlyphContextRow
(* Linking two slots answers false when either id is not a slot (next may be ~1). *)
fun glyph_context_arena_link{i,j:int}(arena: !GlyphContextArena, id: int(i), next: int(j)): bool
fun glyph_context_chain_push{i:int}(
    arena: !GlyphContextArena,
    chain: GlyphContextChain,
    id: int(i)
): GlyphContextChainRead
fun glyph_context_chain_join{p,j:int}(
    arena: !GlyphContextArena,
    previous: int(p),
    next: int(j)
): bool
(* added is the insertion's own added count, already proven a natural by the gate that read it. *)
fun glyph_context_arena_insert{a:nat}(
    arena: &GlyphContextArena >> GlyphContextArena,
    insertion: GlyphContextInsertion,
    added: int(a),
    remaining: &int >> int
): GlyphContextChainRead
