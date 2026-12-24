(* os/stop_signal.sats over the console events of Windows, and the event a wait listens to (os_win/wait.sats). A
   program with a window and no console is asked by its window instead: that is the window's to tell. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/stop_signal.sats"
staload "os_win/stop_signal_c.sats"
staload "os_win/wait.sats"
#include "foundation/checked_ix.hats"

var stop_room: StopRoom?

fn ask_noted():<!ref,!wrt> void = let
    val room = addr@ stop_room
    val (at | ()) = os_stop_take(room)
    val () = room->came := 1
    val event = room->event
    val () = os_stop_give(at | room)
in
    if event <> the_null_ptr then let
        (* no error: the event is open for as long as the program runs *)
        val _ = os_event_set(event)
    in
    end
end

(* What the system runs (os_handler_set), whatever the reason. The program ends in its own time, and this thread with it:
   when the console is closed, the user leaves or the machine goes off, the process is gone as soon as this returns, so it
   does not; the system waits some seconds for that. After Ctrl+C the thread is one that sleeps. *)
fun stop_noted(reason: StopReason): int(1) = let
    val () = ask_noted()
    val () = os_sleep(INFINITE)
in
    1
end

implement stop_signal_came() = let
    val room = addr@ stop_room
    val (at | ()) = os_stop_take(room)
    val came = room->came
    val () = os_stop_give(at | room)
in
    came = 1
end

implement stop_wake() = let
    val room = addr@ stop_room
    val (at | ()) = os_stop_take(room)
    val event = room->event
    val () = os_stop_give(at | room)
in
    event
end

(* Without an event the ask is seen when something else ends the wait. *)
implement stop_signal_watch() = let
    val room = addr@ stop_room
    val (at | ()) = os_stop_take(room)
    val () =
        if room->event = the_null_ptr then
            room->event := os_event_new(the_null_ptr, 1, 0, the_null_ptr)
    val () = os_stop_give(at | room)
    (* without a console there is nobody to ask this way *)
    val _ = os_handler_set(stop_noted, 1)
in
end
