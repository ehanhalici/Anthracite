(* Appends one 32-bit word to a growable word table. The word index follows
   from the length (data); it is proven against the capacity by a plain guard
   (the buffer was just grown), so no per-word run-time index check remains. *)
fun ix_push32_at{c:nat}(b: !BufN(c), len: int, v: int): void = let
  val w = airlock_int(idiv(len, WORD32_BYTES))
in
  if w >= 0 then (if 4*w + 4 <= bufn_capacity(b) then bufn_set32(b, w, v) else anth_die_void())
  else anth_die_void()
end

fun ix_push32(b: &Buf >> _, v: int): void = let
  val len = buf_len(b)
  val need = iadd(len, WORD32_BYTES)
  val () = if buf_cap(b) < need then buf_resize(b, imax(imul(need, 2), 64)) else ()
  val () = buf_set_len(b, need)
  val () = buf_index_var(b)
  val () = ix_push32_at(b, len, v)
  val () = buf_unindex_var(b)
in
end
