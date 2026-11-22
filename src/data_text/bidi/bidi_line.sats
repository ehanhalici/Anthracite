staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"
(* t visual positions: the index column holds 4*t bytes, checked once where it
   is allocated. *)
datavtype BidiOrderOf(t:int) = {c:nat | 4*t <= c} BidiOrder(t) of (BufN(c), int(t))
vtypedef BidiOrder = [t:nat] BidiOrderOf(t)
(* L1 over the scalars 0 <= i < finish of the work. *)
fun bidi_line_reset{w,f:nat | f <= w}(work: !BidiWorkOf(w), finish: int(f), base: int): void
(* L2 over the scalars 0 <= i < finish of the work. *)
fun bidi_line_order{w,f:nat | f <= w}(work: !BidiWorkOf(w), finish: int(f)): BidiOrder
(* L1 then L2 over the whole work. *)
fun bidi_line_whole{w:nat}(work: !BidiWorkOf(w), base: int): BidiOrder
fun bidi_order_count{t:nat}(order: !BidiOrderOf(t)): int
fun bidi_order_ix{t:nat}(order: !BidiOrderOf(t), i: int): Ix(t)
fun bidi_order_at{t:nat}{i:nat | i < t}(order: !BidiOrderOf(t), i: int(i)): int
fun bidi_order_index{t:nat}(order: !BidiOrderOf(t), i: int): int
(* Adds the line's first scalar to every position: line-local to document indices. *)
fun bidi_order_shift{t:nat}(order: !BidiOrderOf(t), start: int): void
fun bidi_order_dispose(order: BidiOrder): void
