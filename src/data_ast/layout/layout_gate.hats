(* The one gate of the layout tables: a caller's int parsed against the size n of the table it
   indexes. The result is the index itself when 0 <= i < n and the typed sentinel ~1 otherwise
   (a negative or a too large index), so a reader below it holds a proven index in [0, n) and
   tests nothing more. *)
#ifndef ANTHRACITE_LAYOUT_GATE_HATS
#define ANTHRACITE_LAYOUT_GATE_HATS

staload "airlock.sats"

macdef NO_INDEX = arith_neg(1)

fn index_below{n:nat}(n: int(n), i: int):<> [k:int | ~1 <= k; k < n] int(k) = let
    val [j:int] j = airlock_int(i)
in
    if j < 0 then
        NO_INDEX
    else if j < n then
        j
    else
        NO_INDEX
end

#endif
