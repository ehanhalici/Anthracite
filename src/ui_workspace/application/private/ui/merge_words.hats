(* The merge window's row table: words in a buffer, grown as needed. *)
fun merge_word_get{k:nat | k <= 2 * MERGE_CHUNKS}(t: &Buf >> _, k: int(k)): int = let
    val () = buf_index_var(t)
    val () = bufn_reserve(t, arith_add(arith_mul(4, k), 4))
    val v = bufn_get32(t, k)
    val () = buf_unindex_var(t)
in
    v
end

fun merge_word_set{k:nat | k <= 2 * MERGE_CHUNKS}(t: &Buf >> _, k: int(k), v: WindowH): void = let
    val () = buf_index_var(t)
    val () = bufn_reserve(t, arith_add(arith_mul(4, k), 4))
    val () = bufn_set32(t, k, v)
in
    buf_unindex_var(t)
end
