(* os/stop_signal.sats over the signals that end a program: one flag, set by their handler. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/stop_signal.sats"
staload "os_posix/stop_signal.sats"

implement stop_signal_watch() = os_stop_signal_watch()

implement stop_signal_came() = os_stop_signal_came() = 1
