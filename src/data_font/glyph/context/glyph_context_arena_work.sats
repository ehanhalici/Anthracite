staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"

(* The id after a node or a count, held at the largest int. *)
fun glyph_context_succ(n: Nat):<> Nat
(* The count one below, held at 0; the sum of two counts, held at the largest int. *)
fun glyph_context_pred(n: Nat):<> Nat
fun glyph_context_sum(a: Nat, b: Nat):<> Nat
(* What a slot not in use yet holds. *)
fun glyph_context_cell_empty():<> GlyphContextCell
fun glyph_context_arena_append(
    arena: &GlyphContextArena >> GlyphContextArena,
    node: GlyphLinkId,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextSlot
fun glyph_context_arena_valid{i:int}(arena: !GlyphContextArena, id: int(i)):<> bool
fun glyph_context_arena_row{i:int}(arena: !GlyphContextArena, id: int(i)):<> GlyphContextRow
(* Linking two slots answers false when either id is not a slot (next may be ~1). *)
fun glyph_context_arena_link{i,j:int}(
    arena: !GlyphContextArena,
    id: int(i),
    next: int(j)
):<!wrt> bool
fun glyph_context_chain_push{i:int}(
    arena: !GlyphContextArena,
    chain: GlyphContextChain,
    id: int(i)
):<1> GlyphContextChainRead
fun glyph_context_chain_join{p,j:int}(
    arena: !GlyphContextArena,
    previous: int(p),
    next: int(j)
):<1> bool
(* added is the insertion's own added count, already proven a natural by the gate that read it. *)
fun glyph_context_arena_insert{a:nat}(
    arena: &GlyphContextArena >> GlyphContextArena,
    insertion: GlyphContextInsertion,
    added: int(a),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextChainRead
