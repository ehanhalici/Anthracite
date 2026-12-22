(* The span cache's lock does not open the commit level (expect_lock_error.cmake): ArenaHeld names
   its lock. *)
#include "core_runtime/kernel/arena.dats"

fn rejected_wrong_lock():<!ref,!wrt> Reserve = let
    val (pf | ()) = k_large_lock()
    val level = k_committed(pf | )
    val () = k_large_unlock(pf | )
in
    level
end
