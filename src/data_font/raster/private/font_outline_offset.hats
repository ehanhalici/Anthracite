(* The offset o + k of a position inside a limit, computed without an addition: the sum of two
   naturals below a limit that itself has no known bound cannot be proven to fit an int, but
   the differences lim - o and (lim - o) - k are naturals and lim minus the last one is o + k
   exactly. The window sizes of a face image (SfntWindow, SfntWindowSlot) carry no upper bound,
   so every position inside one is formed here. *)
fn offset_in{lim,o,k:nat | o + k <= lim}(lim: int(lim), o: int(o), k: int(k)):<> int(o + k) =
    arith_sub(lim, arith_sub(arith_sub(lim, o), k))
