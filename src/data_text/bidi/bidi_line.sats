staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"

(* t visual positions: the order column holds f >= t scalar positions below f, each proven where it is
   written (a typed column), and the offset added to every stored position (line-local to document
   indices, see bidi_order_shift). The column's size f is kept for its release. *)
datavtype BidiOrderOf(t:int) =
    {f:nat | t <= f} BidiOrder(t) of (arrayptr(Ix(f), f), int(f), int(t), int)

vtypedef BidiOrder = [t:nat] BidiOrderOf(t)

(* L1 over the scalars 0 <= i < finish of the work. *)
fun bidi_line_reset{w,f:nat | f <= w}(work: !BidiWorkOf(w), finish: int(f), base: int): void
(* L2 over the scalars 0 <= i < finish of the work. *)
fun bidi_line_order{w,f:nat | f <= w}(work: !BidiWorkOf(w), finish: int(f)): BidiOrder
(* L1 then L2 over the whole work. *)
fun bidi_line_whole{w:nat}(work: !BidiWorkOf(w), base: int): BidiOrder
fun bidi_order_count{t:nat}(order: !BidiOrderOf(t)): int(t)
(* The document index of visual position i: the stored position plus the line offset, read through a checked
   reader (the offset is set by bidi_order_shift, which cannot keep it a natural in the type). *)
fun bidi_order_at{t:nat}{i:nat | i < t}(order: !BidiOrderOf(t), i: int(i)): [s:nat] int(s)
(* The same for a position that is data: @(true, scalar) inside 0..t, @(false, 0) outside; the caller tests the flag. *)
fun bidi_order_opt{t:nat}(order: !BidiOrderOf(t), i: int): @(bool, int)
(* Adds the line's first scalar to every position: line-local to document indices. *)
fun bidi_order_shift{t:nat}(order: !BidiOrderOf(t), start: int): void
fun bidi_order_dispose(order: BidiOrder): void
