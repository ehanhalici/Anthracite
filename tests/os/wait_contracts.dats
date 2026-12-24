(* The runner of tests/os/verify_wait.py: waits as each line of the standard input says (the descriptor of the
   connection, that of the wake, the longest time in milliseconds) and tells what the wait answered. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "os/stop_signal.sats"
staload "os/wake.sats"
staload "os_posix/wait.sats"

#define NONE ~1

fn number_read(): Int = let
    var n: int?
in
    if fileref_load_int(stdin_ref, n) then let
        prval () = opt_unsome(n)
        val v = airlock_int(n)
        prval () = topize(n)
    in
        v
    end else let
        prval () = opt_unnone(n)
    in
        NONE
    end
end

fun waits{k:nat} .<k>. (left: int(k)): void =
    if left = 0 then
        ()
    else let
        val connection = number_read()
        val wake = number_read()
        val ms = number_read()
    in
        if connection < 0 then
            ()
        else if wake < NONE then
            ()
        else let
            var after: Wake = wake
            val ready = descriptors_wait(connection, after, ms)
            val () = println!("ready=", ready, " wake=", after, " came=", stop_signal_came())
            val () = fileref_flush(stdout_ref)
        in
            waits(left - 1)
        end
    end

implement main0() = let
    val () = stop_signal_watch()
    val () = println!("watching")
    val () = fileref_flush(stdout_ref)
in
    waits(100)
end
