(* What ends a wait on a POSIX system: os/stop_signal.sats over the signals that end a program, and
   os_posix/wait.sats over poll(2).
   A signal that comes just before poll sleeps would not end that sleep: the flag was read already and the
   call has not begun. The handler therefore also writes into a pipe the sleep listens to. *)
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
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"

(* ---- The ask to end ---------------------------------------------------------------- *)

implement stop_signal_came() = int_word(stop_asked_now) <> 0

(* Only the first ask is written: into an empty pipe a write neither waits nor fails, so errno stays what
   the code it broke into left there. *)
implement stop_noted(signal) =
    if stop_signal_came() then
        ()
    else let
        val () = stop_ask()
        val told = int_word(stop_told_now)
    in
        if told >= 0 then let
            (* one byte into an empty pipe: there is no other answer *)
            val _ = os_write_text(told, "!", i2sz(1))
        in
        end else
            ()
    end

(* The pipe is the program's own: a program it starts does not get it. *)
fn kept_from_others{d:int}(fd: int(d)):<!wrt> void = let
    (* no error: the descriptor is open *)
    val _ = os_descriptor_flag(fd, F_SETFD, FD_CLOEXEC)
in
end

(* Without a pipe (no descriptor is left) the ask is seen when something else ends the wait. *)
fn stop_pipe_open():<!wrt> void = let
    var ends = @[int][2] (~1)
in
    if os_pipe(ends) = 0 then let
        val () = kept_from_others(int_word(ends.[0]))
        val () = kept_from_others(int_word(ends.[1]))
    in
        stop_ends_are(ends.[1], ends.[0])
    end else
        ()
end

implement stop_signal_watch() = let
    val () =
        if int_word(stop_heard_now) < 0 then
            stop_pipe_open()
        else
            ()
    var action: SignalAction?
    val () = action.sa_handler := STOP_NOTED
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
    var three = @[PollFd] (awaited(connection), awaited(wake), awaited(int_word(stop_heard_now)))
    val ready = int_word(os_poll(three, 3UL, ms))
    val () =
        if ready > 0 then
            if can_wake(three.[1]) then () else wake := ~1
        else
            ()
in
    poll_answer(ready)
end
