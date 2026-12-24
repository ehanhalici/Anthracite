(* What ends a wait on a POSIX system: os/stop_signal.sats over the signals that end a program, and
   os_posix/wait.sats over poll(2). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/answers.sats"
staload "os/stop_signal.sats"
staload "os/wake.sats"
staload "os_posix/wait.sats"
staload "os_posix/wait_c.sats"
#include "foundation/checked_ix.hats"

(* ---- The ask to end ---------------------------------------------------------------- *)

implement stop_signal_came() = int_word(stop_asked_now) <> 0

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

(* ---- Waiting ----------------------------------------------------------------------- *)

(* The gate of what poll(2) answers: ~1 or a count. A value below is a broken producer, logged as
   event=int_range (os/answers.sats) and read as a failure. *)
fn poll_ready{v:int}(v: int(v)):<1> [r:int | r >= ~1] int(r) =
    if v >= ~1 then
        v
    else let
        val () = int_range_rejected{~1,I32_MAX}("plat_wait", v)
    in
        ~1
    end

(* A wait the ask to end broke off is no failure. *)
fn poll_answer{v:int}(ready: int(v)):<1> [r:int | r >= ~1] int(r) =
    if stop_signal_came() then
        0
    else
        poll_ready(ready)

fn awaited{d:int}(fd: int(d)):<!wrt> PollFd = let
    var one: PollFd?
    val () = one.fd := fd
    val () = one.events := POLLIN
    val () = one.revents := 0
in
    one
end

(* Whether the descriptor of an answered poll can still come to have news: one that is closed or broken is
   told of at once by every wait from then on. *)
fn can_wake(one: &PollFd):<> bool =
    g0uint_land(g0int2uint_int_uint(one.revents), POLLERR lor POLLHUP lor POLLNVAL) = 0u

implement descriptors_wait(connection, wake, ms) = let
    var both = @[PollFd] (awaited(connection), awaited(wake))
    val ready = int_word(os_poll(both, 2UL, ms))
    val () =
        if ready > 0 then
            if can_wake(both.[1]) then () else wake := ~1
        else
            ()
in
    poll_answer(ready)
end
