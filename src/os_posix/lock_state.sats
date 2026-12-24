(* On a POSIX system the lock is held by the open descriptor of its file. *)
typedef LockState = [d:nat] int(d)
