(* C boundary of mem.dats: libc byte moves and the checked copy kernels in
   mem.cats (the kernels serve only the legacy copies whose range is not typed). Staloaded
   only by mem.dats; mem.sats is the typed interface. *)

fun c_memcpy(dst: ptr, src: ptr, n: size_t):<!wrt> ptr = "mac#memcpy"
fun c_memset(dst: ptr, src: int, n: size_t):<!wrt> ptr = "mac#memset"
(* The proven range copies (bufn_copy, bufn_move, buf_append_range): the ranges may overlap. *)
fun c_memmove(dst: ptr, src: ptr, n: size_t):<!wrt> ptr = "mac#memmove"
fun anth_buf_copy_c(
    dst: ptr,
    dst_cap: int,
    dst_off: int,
    src: ptr,
    src_cap: int,
    src_off: int,
    n: int
):<!wrt> void = "mac#anth_buf_copy"
fun anth_copy_to_ptr_c(
    src: ptr,
    src_cap: int,
    src_off: int,
    dst: ptr,
    dst_cap: int,
    dst_off: int,
    n: int
):<!wrt> void = "mac#anth_copy_to_ptr"
