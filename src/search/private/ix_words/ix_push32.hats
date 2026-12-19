(* Appends one 32-bit word to a growable word table. The table grows to hold
   len + 4 bytes (bufn_reserve proves it in the type), and the word index
   len / 4 follows from the length, so the write has no run-time check. *)
fn ix_push32(b: &Buf >> _, v: int):<1> void = let
    val () = buf_index_var(b)
    val len = bufn_len(b)
    val () = bufn_reserve(b, len + WORD32_BYTES)
    val () = bufn_set32(b, len / WORD32_BYTES, v)
    val () = bufn_set_len(b, len + WORD32_BYTES)
in
    buf_unindex_var(b)
end
