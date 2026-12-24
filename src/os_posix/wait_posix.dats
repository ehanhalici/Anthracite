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

fn signal_handled(signal: SignalNumber, handler: SignalHandler):<!wrt> void = let
    var action: SignalAction?
    val () = action.sa_handler := handler
    val () = action.sa_flags := 0
    (* no error: the action is there *)
    val _ = os_hold_none(action)
    (* no error: a signal of this name can be handled *)
    val _ = os_sigaction(signal, action, the_null_ptr)
in
end

implement stop_signal_watch() = let
    val () =
        if int_word(stop_heard_now) < 0 then
            stop_pipe_open()
        else
            ()
    val () = signal_handled(SIGINT, STOP_NOTED)
    val () = signal_handled(SIGTERM, STOP_NOTED)
    val () = signal_handled(SIGHUP, STOP_NOTED)
in
    signal_handled(SIGQUIT, STOP_NOTED)
end

implement pipe_broken(signal) = ()

(* Handled and not ignored: a program that is started takes over what is ignored. *)
implement broken_pipe_watch() = signal_handled(SIGPIPE, PIPE_BROKEN)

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

fn awaited{d:int}(fd: int(d), events: AnyInt):<!wrt> PollFd = let
    var one: PollFd?
    val () = one.fd := fd
    val () = one.events := events
    val () = one.revents := 0
in
    one
end

(* What is asked of poll(2): it tells of an end or an error unasked. *)
fn events_of(listening: Listening):<> AnyInt =
    case+ listening of
    | ListenRead() => POLLIN
    | ListenWrite() => POLLOUT
    | ListenBoth() => POLLIN_OR_OUT

(* What poll(2) told of a descriptor. One that is closed or broken is told of at once by every wait from then
   on. *)
fn news_in(one: &PollFd):<> News = let
    val told = g0int2uint_int_uint(one.revents)
in
    if g0uint_land(told, POLLERR lor POLLHUP lor POLLNVAL) <> 0u then
        NewsEnded()
    else if told <> 0u then
        NewsReady()
    else
        NewsNone()
end

implement listened(fd, listening) = @{fd = fd, listening = listening, news = NewsNone()}

(* The places of poll's list: the window's descriptors, then the wake and the pipe of the ask to end. *)
#define PLACES 8
#define WAKE_PLACE 6
#define STOP_PLACE 7

fun all_asked{n,i:nat | i <= n; n <= LISTENED_MAX} .<n-i>. (
    listened: &(@[Listened][n]),
    n: int(n),
    i: int(i),
    places: &(@[PollFd][PLACES]) >> _
):<!wrt> void =
    if i < n then let
        val one = listened.[i]
        val () = places.[i] := awaited(one.fd, events_of(one.listening))
    in
        all_asked(listened, n, i + 1, places)
    end else
        ()

fun all_told{n,i:nat | i <= n; n <= LISTENED_MAX} .<n-i>. (
    listened: &(@[Listened][n]) >> _,
    n: int(n),
    i: int(i),
    places: &(@[PollFd][PLACES])
):<!wrt> void =
    if i < n then let
        val one = listened.[i]
        val () = listened.[i] := @{
            fd = one.fd,
            listening = one.listening,
            news = news_in(places.[i])
        }
    in
        all_told(listened, n, i + 1, places)
    end else
        ()

implement descriptors_listen(listened, n, wake, ms) = let
    var places = @[PollFd][PLACES] (awaited(~1, POLLIN))
    val () = all_asked(listened, n, 0, places)
    val () = places.[WAKE_PLACE] := awaited(wake, POLLIN)
    val () = places.[STOP_PLACE] := awaited(int_word(stop_heard_now), POLLIN)
    val ready = int_word(os_poll(places, 8UL, ms))
    (* a poll that failed wrote nothing: no place has news *)
    val () = all_told(listened, n, 0, places)
    val () =
        case+ news_in(places.[WAKE_PLACE]) of
        | NewsEnded() => wake := ~1
        | NewsReady() => ()
        | NewsNone() => ()
in
    poll_answer(ready)
end

implement descriptors_wait(connection, wake, ms) = let
    var one = @[Listened][1] (listened(count_or_none(connection), ListenRead()))
in
    descriptors_listen(one, 1, wake, ms)
end
