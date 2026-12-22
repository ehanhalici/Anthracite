(* The lock of one ring opens no other ring (expect_lock_error.cmake): RingHeld names its ring. *)
#include "core_runtime/kernel/workers.dats"

fn rejected_other_ring(w: wid):<!ref> uint = let
    val (pf | ()) = k_ring_lock(w, 1)
    val tail = k_tail(pf | w, RING_JOBS)
    val () = k_ring_unlock(pf | w, 1)
in
    tail
end
