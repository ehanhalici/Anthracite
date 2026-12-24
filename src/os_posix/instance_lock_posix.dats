(* os/instance_lock.sats over an advisory lock on the lock file. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/instance_lock.sats"
staload "os_posix/instance_lock_c.sats"
#include "foundation/checked_ix.hats"

implement instance_lock(path) = let
    var pid: int = 0
    val held = int_word(os_instance_lock(path, pid))
    val named = int_word(pid)
in
    if held >= 0 then
        LockTaken(held)
    else if held = ~1 then
        LockTakenBy((if named > 0 then named else 0): Nat)
    else
        LockNoFile()
end

implement instance_unlock(hold) = os_instance_unlock(hold)
