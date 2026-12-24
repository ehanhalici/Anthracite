(* On Windows the lock is held by the open handle of its file, with the right to close it: one that is held is
   given back exactly once. *)
staload "os_win/handle.sats"

vtypedef LockState = [l:agz] (Held(l) | ptr(l))
