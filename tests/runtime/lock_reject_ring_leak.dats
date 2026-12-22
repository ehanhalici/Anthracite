(* A ring lock that is not released (expect_lock_error.cmake): RingHeld is linear. *)
#include "core_runtime/kernel/workers.dats"

fn rejected_leak(w: wid):<!ref> uint = let
    val (pf | ()) = k_ring_lock(w, RING_JOBS)
in
    k_tail(pf | w, RING_JOBS)
end
