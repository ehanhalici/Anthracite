(* The lock that lets one Anthracite run in a configuration directory. It ends with the process that holds
   it, however that ends. *)
staload STATE = "os_posix/lock_state.sats"

vtypedef LockHold = $STATE.LockState

datavtype LockTry =
    | LockTaken of LockHold
    (* another process holds it: the pid the file names, 0 for none *)
    | LockTakenBy of Nat
    (* the lock file cannot be opened *)
    | LockNoFile of ()

fun instance_lock(path: string):<!wrt> LockTry
fun instance_unlock(hold: LockHold):<!wrt> void
