(* C boundary of mem.dats: libc byte moves. Staloaded only by mem.dats; mem.sats is the typed
   interface. *)

fun c_memcpy(dst: ptr, src: ptr, n: size_t):<!wrt> ptr = "mac#memcpy"
fun c_memset(dst: ptr, src: int, n: size_t):<!wrt> ptr = "mac#memset"
(* The proven range copies (bufn_copy, bufn_move, buf_append_range): the ranges may overlap. *)
fun c_memmove(dst: ptr, src: ptr, n: size_t):<!wrt> ptr = "mac#memmove"
