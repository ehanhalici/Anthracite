(* On a POSIX system what ends a wait is a descriptor with something to read; ~1 is none. *)
typedef WakeState = [d:int | d >= ~1] int(d)
