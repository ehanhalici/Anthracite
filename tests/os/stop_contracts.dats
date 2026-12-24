(* The runner of tests/os/verify_stop.py: notes the ask to end and tells when it came, within a minute. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "os/process.sats"
staload "os/stop_signal.sats"

(* Whether the ask comes within so many rests of a hundredth of a second; a signal ends a rest early. *)
fun comes{n:nat} .<n>. (rests: int(n)): bool =
    if stop_signal_came() then
        true
    else if rests > 0 then let
        val _ = pause_microseconds(10000) (* a rest cut short is what is waited for *)
    in
        comes(rests - 1)
    end else
        false

implement main0() = let
    val () = stop_signal_watch()
    val () = println!("came=", stop_signal_came())
    val () = fileref_flush(stdout_ref)
in
    println!("came=", comes(6000))
end
