staload "data_font/glyph/run/glyph_run_types.sats"
staload "foundation/arith.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

(* Reusable, linked matching slots. Slot IDs are arena-local; values are stable
   source-run node IDs. Each active context owns its own logical slot chain. *)
(* The most slots an arena may ask for: 2^28 bytes of allocation at 16 bytes a slot. *)
stadef GLYPH_CONTEXT_SLOTS_MAX = 16777216

(* A slot: the run node it stands for and the next slot of its chain, or ~1 at the chain's end. *)
typedef GlyphContextCell = @{
    value = Nat,
    next = GlyphLinkId
}

(* Slots 0 .. u - 1 of the c allocated ones are in use, and at most m may ever be. *)
datavtype GlyphContextArena =
    {l:addr}{u,c,m:nat | u <= c; c <= m; m <= GLYPH_CONTEXT_SLOTS_MAX} GlyphContextArena of (
        arrayptr(GlyphContextCell, l, c),
        int(u),
        int(c),
        int(m)
    )

(* head and tail are slot ids, or ~1 while the chain is empty (count 0). The ids carry their
   value in the type. The count is what the caller states: that it is the number of slots the chain
   really has is checked by the rebase gate (glyph_context_arena_chain_count). *)
typedef GlyphContextChainOf(n:int) = [h,t:int] @{
    head = int(h),
    tail = int(t),
    count = int(n)
}

typedef GlyphContextChain = [n:nat] GlyphContextChainOf(n)

(* One slot row: the value (a run node) and next words of slot id; outside the arena found is
   false and both words are ~1. *)
typedef GlyphContextRow = [b:bool][v,n:int | (b && v >= 0) || (~b && v == ~1 && n == ~1)] @{
    found = bool(b),
    value = int(v),
    next = int(n)
}

(* id is the new slot when status is applied, otherwise ~1; nothing below ~1 exists. *)
typedef GlyphContextSlot = [i:int | i >= ~1] @{
    status = GlyphPassStatus,
    id = int(i)
}

typedef GlyphContextChainRead = @{
    status = GlyphPassStatus,
    chain = GlyphContextChain
}

(* node is the run node when status is applied, otherwise ~1. *)
typedef GlyphContextNode = @{
    status = GlyphPassStatus,
    node = GlyphLinkId
}

(* added counts the nodes a Multiple substitution inserted after its first: a sequence of k >= 1
   glyphs adds k - 1, every other step 0, so a natural by the type. *)
typedef GlyphContextInsertion = @{
    node = GlyphLinkId,
    first = Nat,
    added = [a:nat] int(a)
}
