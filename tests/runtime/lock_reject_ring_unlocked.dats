(* Reading a ring's index without its lock (expect_lock_error.cmake): no RingHeld, no access. *)
#include "core_runtime/kernel/workers.dats"

fn rejected_unlocked(w: wid):<!ref> uint = k_tail(w, RING_JOBS)
