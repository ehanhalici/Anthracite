(* The system asks the program to end (the terminal closed, a session ends, the user stopped it). *)

(* From now on the ask is noted instead of ending the program at once. *)
fun stop_signal_watch():<!ref,!wrt> void
fun stop_signal_came():<!ref> bool
