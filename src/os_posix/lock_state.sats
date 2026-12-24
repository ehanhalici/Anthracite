(* On a POSIX system the lock is held by the open descriptor of its file, with the right to close it: one
   that is held is given back exactly once. *)
staload "os_posix/descriptor.sats"

vtypedef LockState = [d:nat] (FdHeld(d) | int(d))
