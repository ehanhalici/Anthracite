(* C boundary of mem.dats: libc byte moves and the checked copy kernels in
   mem.cats. Staloaded only by mem.dats; mem.sats is the typed interface. *)

fun c_memcpy(dst: ptr, src: ptr, n: size_t): ptr = "mac#memcpy"
fun c_memset(dst: ptr, src: int, n: size_t): ptr = "mac#memset"
fun anth_buf_copy_c(
    dst: ptr,
    dst_cap: int,
    dst_off: int,
    src: ptr,
    src_cap: int,
    src_off: int,
    n: int
): void = "mac#anth_buf_copy"
fun anth_copy_to_ptr_c(
    src: ptr,
    src_cap: int,
    src_off: int,
    dst: ptr,
    dst_cap: int,
    dst_off: int,
    n: int
): void = "mac#anth_copy_to_ptr"
