(* Another heap's remote list without its lock (expect_lock_error.cmake): no HeapHeld, no access. *)
#include "core_runtime/kernel/arena.dats"

fn rejected_unlocked(h: hid):<!ref> ptr = k_heap_remote(h)
