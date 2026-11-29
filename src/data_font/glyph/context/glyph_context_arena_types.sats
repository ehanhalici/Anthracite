staload "mem.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

(* Reusable, linked matching slots. Slot IDs are arena-local; values are stable
   source-run node IDs. Each active context owns its own logical slot chain. *)
(* Capacity c bytes holds the u slot rows of two words each: 8*u <= c, so every
   valid slot id (< u) addresses proven words. *)
datavtype GlyphContextArena =
    {c,u:nat | 8 * u <= c} GlyphContextArena of (BufN(c), int(u), int)

(* head and tail are slot ids, or ~1 while the chain is empty (count 0). *)
typedef GlyphContextChain = @{
    head = int,
    tail = int,
    count = int
}

(* One slot row: the value and next words of slot id; found is false outside the arena. *)
typedef GlyphContextRow = @{
    found = bool,
    value = int,
    next = int
}

(* id is the new slot when status is applied, otherwise ~1. *)
typedef GlyphContextSlot = @{
    status = GlyphPassStatus,
    id = int
}

typedef GlyphContextChainRead = @{
    status = GlyphPassStatus,
    chain = GlyphContextChain
}

(* node is the run node when status is applied, otherwise ~1. *)
typedef GlyphContextNode = @{
    status = GlyphPassStatus,
    node = int
}

typedef GlyphContextInsertion = @{
    node = int,
    first = int,
    added = int
}
