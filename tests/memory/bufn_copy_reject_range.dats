#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"

(* Must be rejected (d + k <= n): 4 bytes at offset 6 leave a buffer of 8. *)
fn rejected_copy(): void = let
    val dst = bufn_make(8)
    val src = bufn_make(8)
    val () = bufn_copy(dst, 6, src, 0, 4)
    val () = bufn_free(src)
in
    bufn_free(dst)
end
