(* What can end a wait besides a window event: something of the system that has news to tell (the file
   change notifications). Its kind is the operating system's. *)
staload STATE = "os_posix/wake_state.sats"

typedef Wake = $STATE.WakeState
