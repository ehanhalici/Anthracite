(* The merge window's row table: words in a buffer, grown as needed. *)
fun merge_word_get(t: &Buf >> _, i: int): int = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(t)
        val () = bufn_reserve(t, 4 * k + 4)
        val v = bufn_get32(t, k)
        val () = buf_unindex_var(t)
    in
        v
    end else
        0
end

fun merge_word_set(t: &Buf >> _, i: int, v: int): void = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(t)
        val () = bufn_reserve(t, 4 * k + 4)
        val () = bufn_set32(t, k, v)
    in
        buf_unindex_var(t)
    end else
        ()
end
