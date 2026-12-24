(* os/stop_signal.sats over the signals that end a program: one flag, set by their handler. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/stop_signal.sats"
staload "os_posix/stop_signal.sats"
#include "foundation/checked_ix.hats"

implement stop_signal_watch() = let
    var action: SignalAction?
    val () = action.sa_handler := STOP_NOTE
    val () = action.sa_flags := 0
    (* no error: the action is there *)
    val _ = os_hold_none(action)
    (* no error: a signal of this name can be handled *)
    val _ = os_sigaction(SIGINT, action, the_null_ptr)
    (* the same *)
    val _ = os_sigaction(SIGTERM, action, the_null_ptr)
    (* the same *)
    val _ = os_sigaction(SIGHUP, action, the_null_ptr)
    (* the same *)
    val _ = os_sigaction(SIGQUIT, action, the_null_ptr)
in
end

implement stop_signal_came() = int_word(stop_asked_now) <> 0
