(* Whether the pool runs, read without the lock of its start (expect_lock_error.cmake). *)
#include "core_runtime/kernel/workers.dats"

fn rejected_unlocked():<!ref> int = k_pool_started()
