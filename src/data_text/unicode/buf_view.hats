(* Indexed access to owned buffers whose offset is data, not a literal.
   The offset crosses one airlock (airlock_below / airlock_word: the same
   run-time check, and the same abort, as buf_get / buf_get32) and the access
   itself is then a proven bufn_* access. Include after staload "mem.sats" and
   staload "airlock.sats".
   bv_*     : on a BufN(n) the caller already holds.
   field_*  : on a Buf stored in a record field (pattern @C(...)): the field
              is viewed as BufN for this one access and returned to Buf. *)
fun bv_get{n:nat}(b: !BufN(n), i: int): int =
  bufn_get(b, airlock_below(i, bufn_capacity(b)))
fun bv_set{n:nat}(b: !BufN(n), i: int, v: int): void =
  bufn_set(b, airlock_below(i, bufn_capacity(b)), v)
fun bv_get32{n:nat}(b: !BufN(n), i: int): int =
  bufn_get32(b, airlock_word(i, bufn_capacity(b)))
fun bv_set32{n:nat}(b: !BufN(n), i: int, v: int): void =
  bufn_set32(b, airlock_word(i, bufn_capacity(b)), v)
fun field_get(b: &Buf >> _, i: int): int = let
  val () = buf_index_var(b) val v = bv_get(b, i) val () = buf_unindex_var(b)
in v end
fun field_set(b: &Buf >> _, i: int, v: int): void = let
  val () = buf_index_var(b) val () = bv_set(b, i, v) val () = buf_unindex_var(b)
in () end
fun field_get32(b: &Buf >> _, i: int): int = let
  val () = buf_index_var(b) val v = bv_get32(b, i) val () = buf_unindex_var(b)
in v end
fun field_set32(b: &Buf >> _, i: int, v: int): void = let
  val () = buf_index_var(b) val () = bv_set32(b, i, v) val () = buf_unindex_var(b)
in () end
