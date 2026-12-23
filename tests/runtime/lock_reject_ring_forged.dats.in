(* A RingHeld made without the lock (expect_lock_error.cmake): its constructor is not visible. *)
#include "core_runtime/kernel/workers.dats"

fn rejected_forged(w: wid):<!ref> uint = let
    prval pf = RingLockedIntro()
    val tail = k_tail(pf | w, RING_JOBS)
    val () = k_ring_unlock(pf | w, RING_JOBS)
in
    tail
end
