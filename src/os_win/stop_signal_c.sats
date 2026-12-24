%{#
#include <windows.h>
%}

(* What Windows tells a program that has to end, as it answers: stop_signal_win.dats alone imports this face. *)
staload "os_win/handle.sats"

(* Why the program has to end: the user stopped it (Ctrl+C and Ctrl+Break), or its console is closed, the user leaves or
   the machine goes off. *)
typedef StopReason = $extype "DWORD"

(* What runs, in a thread of its own, when it has to: 1 when the ask was taken. After any of the later reasons the
   process is gone as soon as this returns. *)
typedef StopHandler = (StopReason) -<fun1> int(1)

(* Every int is 0 when the call failed. *)
fun os_handler_set(handler: StopHandler, add: int):<!ref,!wrt> int = "mac#SetConsoleCtrlHandler"

(* An event of the program's own that nobody closes: it is there for as long as the program runs. Null when there is none.
   attributes and name are the_null_ptr; with by_hand 1 it stays set once it is. *)
fun os_event_new(
    attributes: ptr,
    by_hand: int,
    is_set: int,
    name: ptr
):<!wrt> ptr = "mac#CreateEventW"
fun os_event_set(event: ptr):<!wrt> int = "mac#SetEvent"

macdef INFINITE = $extval(uint, "INFINITE")

fun os_sleep(milliseconds: uint):<!wrt> void = "mac#Sleep"

(* Whether the ask came, and the event that is set then. All zeros is a program that does not listen. *)
typedef StopRoom = @{
    lock = ptr,
    event = ptr,
    came = natLte(1)
}

(* A room in static storage starts as zeros, an open lock among them; what is in it is had from the lock alone. *)
fun os_stop_take{l:addr}(room: ptr(l)):<!ref>(StopRoom @ l | void) = "mac#AcquireSRWLockExclusive"
fun os_stop_give{l:addr}(
    lent: StopRoom @ l | room: ptr(l)
):<!ref> void = "mac#ReleaseSRWLockExclusive"
