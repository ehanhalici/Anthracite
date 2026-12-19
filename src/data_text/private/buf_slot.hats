(* Owners of counted columns (n elements, every column holds at least the
   bytes of n elements) validate a data-dependent index once, with a plain
   branch against n, and then access the columns at the proven index.
   Include after staload "mem.sats" and staload "airlock.sats".
   alloc : a column of at least k bytes ; the owner proves the capacity at allocation (never smaller than 1). *)
fn alloc{k:nat}(bytes: int(k)):<1> [c:nat | k <= c] BufN(c) =
    if bytes > 0 then
        bufn_make(bytes)
    else
        bufn_make(1)
