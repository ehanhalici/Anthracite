(* What can end a wait besides a window event: something of the system that has news to tell (the file
   change notifications). Its kind is the operating system's. *)
#if defined(ANTHRACITE_OS_WIN)
#then
staload STATE = "os_win/wake_state.sats"
#else
staload STATE = "os_posix/wake_state.sats"

#endif

typedef Wake = $STATE.WakeState
