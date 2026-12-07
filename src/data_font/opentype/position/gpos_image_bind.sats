staload "mem.sats"

(* A position lookup is bound to the first m bytes of the image it is parsed from. It is read with
   an image of nb bytes only when m <= nb: the one comparison of a lookup query, after which every
   subtable and coverage of it is a proven read. *)
fun gpos_image_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb)
(* The one bind-mismatch log of the position lookup: the lookup is answered as a miss. *)
fun gpos_image_refused(): void
