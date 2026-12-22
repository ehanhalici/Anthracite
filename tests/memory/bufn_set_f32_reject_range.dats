#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"

(* Must be rejected (4 * i + 4 <= n): word 2 ends at byte 12 of a buffer of 8. *)
fn rejected_store(): void = let
    val b = bufn_make(8)
    val () = bufn_set_f32(b, 2, 1.0f)
in
    bufn_free(b)
end
