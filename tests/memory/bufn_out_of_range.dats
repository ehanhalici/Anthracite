#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"

(* Must be rejected by patsopt -tc: index 8 is not below the capacity 8. *)
implement main0() = let
    val b = bufn_make(8)
    val v = bufn_get(b, 8)
    val () = bufn_free(b)
in
    println!(v)
end
