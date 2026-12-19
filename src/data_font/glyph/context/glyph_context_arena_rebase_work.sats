staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

typedef GlyphContextRebaseStep = [p:int] @{
    status = GlyphPassStatus,
    previous = int(p),
    chain = GlyphContextChain
}

(* The count of a chain that names slots of the arena, proven a natural: valid is false (and
   the count 0) for a chain whose count is negative, past the used slots, or whose ends are
   not slots. *)
typedef GlyphContextChainCount = [b:bool][k:int | (b && k >= 0) || (~b && k == 0)] @{
    valid = bool(b),
    count = int(k)
}

(* The added count of an insertion, parsed once from the plain record: a natural, 0 when the
   record's own count is negative (which the status reports). *)
typedef GlyphContextInsertionRead = [a:nat] @{
    status = GlyphPassStatus,
    added = int(a)
}

fun glyph_context_arena_remove{i,p,j:int}(
    arena: !GlyphContextArena,
    chain: GlyphContextChain,
    id: int(i),
    previous: int(p),
    next: int(j)
):<1> GlyphContextChainRead
fun glyph_context_arena_splice{i,j:int}(
    arena: !GlyphContextArena,
    chain: GlyphContextChain,
    id: int(i),
    next: int(j),
    inserted: GlyphContextChain
):<1> GlyphContextChainRead
fun glyph_context_arena_rebase_step{n,a:nat}{i,p,j:int}(
    arena: &GlyphContextArena >> GlyphContextArena,
    chain: GlyphContextChain,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    id: int(i),
    previous: int(p),
    next: int(j),
    insertion: GlyphContextInsertion,
    added: int(a),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextRebaseStep
fun glyph_context_arena_chain_count(
    arena: !GlyphContextArena,
    chain: GlyphContextChain
):<> GlyphContextChainCount
fun glyph_context_arena_insertion_valid{n:nat}(
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    insertion: GlyphContextInsertion,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextInsertionRead
