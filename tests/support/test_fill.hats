(* The length set to the whole capacity: a fixture made by writing its bytes in place is read over
   all of them. *)
fun test_fill(b: !Buf): void = let
    val () = buf_index_borrow(b)
    val () = bufn_set_len(b, bufn_capacity(b))
in
    buf_unindex_borrow(b)
end
