(* The renderer's one parse of a span it is given: node positions are stored
   32 bit words, not yet known to lie in the text, so a walk over the text or
   the node table reads its span once here, against the size of that table. *)

(* A span [start, finish) of a table of n entries: 0 <= start <= finish <= n, or both ends ~1
   when the span given is not one (a negative start, an end before its start, an end past n). *)
typedef SpanIn(n:int) = [s,f:int | ~1 <= s; s <= f; f <= n] @{
    start = int(s),
    finish = int(f)
}

fun span_in{n:nat}{s,f:int}(n: int(n), s: int(s), f: int(f)): SpanIn(n) =
    if s < 0 then
        @{start = ~1, finish = ~1}
    else if s > f then
        @{start = ~1, finish = ~1}
    else if f <= n then
        @{start = s, finish = f}
    else
        @{start = ~1, finish = ~1}

#include "foundation/quotient.hats"
