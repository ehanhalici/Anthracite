staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"
(* t visual positions: the index column holds 4*t bytes, checked once where it
   is allocated. *)
datavtype BidiOrderOf(t:int) = {c:nat | 4*t <= c} BidiOrder(t) of (BufN(c), int(t))
vtypedef BidiOrder = [t:nat] BidiOrderOf(t)
fun bidi_line_reset(work: !BidiWork, start: int, finish: int, base: int): void
fun bidi_line_order(work: !BidiWork, start: int, finish: int): BidiOrder
fun bidi_order_count{t:nat}(order: !BidiOrderOf(t)): int
fun bidi_order_index{t:nat}(order: !BidiOrderOf(t), i: int): int
(* Adds the line's first scalar to every position: line-local to document indices. *)
fun bidi_order_shift{t:nat}(order: !BidiOrderOf(t), start: int): void
fun bidi_order_dispose(order: BidiOrder): void
