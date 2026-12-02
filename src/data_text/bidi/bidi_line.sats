staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/bidi/bidi_types.sats"

(* t visual positions: the order column holds f >= t scalar positions below f, each proven where it is
   written (a typed column), and the offset o added to every stored position (line-local to document
   indices). o + f is a size, so a document index fits an int. The column's size f is kept for its
   release. *)
datavtype BidiOrderOf(t:int) =
    {f,o:nat | t <= f; o + f <= SZ_MAX} BidiOrder(t) of (arrayptr(Ix(f), f), int(f), int(t), int(o))

vtypedef BidiOrder = [t:nat] BidiOrderOf(t)

(* L1 over the scalars 0 <= i < finish of the work. *)
fun bidi_line_reset{w,f:nat | f <= w}(work: !BidiWorkOf(w), finish: int(f), base: int): void
(* L2 over the scalars 0 <= i < finish of the work. *)
fun bidi_line_order{w,f:nat | f <= w}(work: !BidiWorkOf(w), finish: int(f)): BidiOrder
(* L2 over the scalars 0 <= i < finish of a work whose position 0 is the scalar start of the
   document: the visual positions are document indices. *)
fun bidi_line_order_from{w,f,s:nat | f <= w; s + f <= SZ_MAX}(
    work: !BidiWorkOf(w),
    finish: int(f),
    start: int(s)
): BidiOrder
(* L1 then L2 over the whole work. *)
fun bidi_line_whole{w:nat}(work: !BidiWorkOf(w), base: int): BidiOrder
fun bidi_order_count{t:nat}(order: !BidiOrderOf(t)): int(t)
(* The document index of visual position i: the stored position plus the line offset. *)
fun bidi_order_at{t:nat}{i:nat | i < t}(order: !BidiOrderOf(t), i: int(i)): [s:nat] int(s)
(* The same for a position that is data: the document index inside 0..t, ~1 outside. *)
fun bidi_order_read{t:nat}{i:int}(order: !BidiOrderOf(t), i: int(i)): [s:int | s >= ~1] int(s)
(* The plain-int form for callers whose position is not typed yet: @(true, scalar) inside 0..t,
   @(false, 0) outside; the caller tests the flag. *)
fun bidi_order_opt{t:nat}(order: !BidiOrderOf(t), i: int): @(bool, int)
fun bidi_order_dispose(order: BidiOrder): void
