staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"

fun glyph_context_arena_make(maximum: Nat):<1> GlyphContextArena
fun glyph_context_arena_dispose(arena: GlyphContextArena):<1> void
fun glyph_context_arena_reset(arena: &GlyphContextArena >> GlyphContextArena):<!wrt> void
fun glyph_context_chain_empty():<> GlyphContextChain
(* The first count nodes of the span's input run, as a new chain. *)
fun glyph_context_arena_capture{x,c:nat | x <= SZ_MAX; 1 <= c; c <= x; c <= 65535}(
    arena: &GlyphContextArena >> GlyphContextArena,
    w: !GlyphContextWindow,
    span: GlyphWindowSpanOf(x),
    count: int(c),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextChainRead
(* The run node of a position the chain counts. *)
fun glyph_context_arena_node{n,i:nat | i < n}(
    arena: !GlyphContextArena,
    chain: GlyphContextChainOf(n),
    index: int(i),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextNode
(* Reconcile a completed child edit with each active parent's matched sequence.
   Surviving nodes retain their slot, removed nodes disappear, and Multiple's
   new nodes enter immediately after its preserved first node. Never re-filter
   the original match against the output glyph classes. *)
fun glyph_context_arena_rebase{n:nat}(
    arena: &GlyphContextArena >> GlyphContextArena,
    chain: GlyphContextChain,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    insertion: GlyphContextInsertion,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphContextChainRead
