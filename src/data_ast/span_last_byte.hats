#ifndef ANTHRACITE_SPAN_LAST_BYTE_HATS
#define ANTHRACITE_SPAN_LAST_BYTE_HATS

staload "airlock.sats"
staload "foundation/arith.sats"

(* The last byte a span [start, finish) covers, or its start when it is empty: the larger of start
   and finish - 1. *)
fn span_last_byte{s,f:nat}(start: int(s), finish: int(f)):<> [r:nat | r == s || r < f] int(r) =
    if finish > start then
        arith_sub(finish, 1)
    else
        start

#endif
