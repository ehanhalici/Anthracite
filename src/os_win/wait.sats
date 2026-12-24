(* What the window's wait on Windows needs of the system besides the messages. *)
staload "os_win/wake_state.sats"

(* Set, and left set, once the system asks the program to end (os/stop_signal.sats); null before
   stop_signal_watch, or when there is none to be had. *)
fun stop_wake():<!ref> WakeState
