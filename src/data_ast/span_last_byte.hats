#ifndef ANTHRACITE_SPAN_LAST_BYTE_HATS
#define ANTHRACITE_SPAN_LAST_BYTE_HATS

staload "airlock.sats"
staload "foundation/arith.sats"

(* The last byte a span [start, finish) covers, or its start when it is empty: the larger of start
   and finish - 1. A finish above the start is above the smallest int, so the step cannot
   overflow. *)
fn span_last_byte(start: I32, finish: I32):<> I32 =
    if finish > start then
        arith_sub(finish, 1)
    else
        start

#endif
