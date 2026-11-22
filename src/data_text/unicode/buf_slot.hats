(* Owners of counted columns (n elements, every column holds at least the
   bytes of n elements) validate a data-dependent index once, with a plain
   branch against n, and then access the columns at the proven index.
   Include after staload "mem.sats" and staload "airlock.sats".
   slot  : the index as a proven position below n, or ~1 when it is outside.
   alloc : a column of at least k bytes; the capacity is checked once here. *)
fun slot_check{n:nat}(index: int, count: int(n)): [k:int | ~1 <= k; k < n] int(k) = let
  val i = airlock_int(index)
in if i >= 0 then (if i < count then i else ~1) else ~1 end

fun alloc{k:nat}(bytes: int(k)): [c:nat | k <= c] BufN(c) = let
  val b = buf_index_open(buf_make(bytes))
in if bufn_capacity(b) >= bytes then b else let
    val () = anth_die_drop(b) in anth_die_box() end end
