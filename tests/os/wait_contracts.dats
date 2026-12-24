(* The runner of tests/os/verify_wait.py: waits as each line of the standard input says and tells what the wait
   answered. A line is 0, the wake, the longest time in milliseconds and the one connection that is only read
   (descriptors_wait); or 6, the wake, the time, and six descriptors, each with what is listened for there (0 to
   read, 1 to write, 2 both; descriptors_listen). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "os/stop_signal.sats"
staload "os/wake.sats"
staload "os_posix/wait.sats"

#define NONE ~2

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

fn listening_of(n: Int): Listening =
    if n = 0 then
        ListenRead()
    else if n = 1 then
        ListenWrite()
    else
        ListenBoth()

fn news_name(news: News): string =
    case+ news of
    | NewsNone() => " none"
    | NewsReady() => " ready"
    | NewsEnded() => " ended"

fn listened_read(): Listened = let
    val fd = number_read()
    val listening = listening_of(number_read())
in
    if fd >= 0 then
        listened(fd, listening)
    else
        listened(~1, listening)
end

fun all_read{n,i:nat | i <= n} .<n-i>. (all: &(@[Listened][n]) >> _, n: int(n), i: int(i)): void =
    if i < n then let
        val () = all.[i] := listened_read()
    in
        all_read(all, n, i + 1)
    end else
        ()

fun all_told{n,i:nat | i <= n} .<n-i>. (all: &(@[Listened][n]), n: int(n), i: int(i)): void =
    if i < n then let
        val one = all.[i]
        val () = print(news_name(one.news))
    in
        all_told(all, n, i + 1)
    end else
        ()

fn waited(ready: Int, wake: Wake): void = let
    val () = println!(" ready=", ready, " wake=", wake, " came=", stop_signal_came())
in
    fileref_flush(stdout_ref)
end

fn wait_for_one(wake_told: Wake, ms: Int): void = let
    var wake: Wake = wake_told
    val ready = descriptors_wait(number_read(), wake, ms)
in
    waited(ready, wake)
end

fn wait_for_six(wake_told: Wake, ms: Int): void = let
    var wake: Wake = wake_told
    var all = @[Listened][6] (listened(~1, ListenRead()))
    val () = all_read(all, 6, 0)
    val ready = descriptors_listen(all, 6, wake, ms)
    val () = all_told(all, 6, 0)
in
    waited(ready, wake)
end

(* False after the last line. *)
fn step(count: Int, wake: Int, ms: Int): bool = let
    val wake_told = (if wake >= ~1 then wake else ~1): Wake
in
    if count < 0 then
        false
    else if count = 0 then let
        val () = wait_for_one(wake_told, ms)
    in
        true
    end else let
        val () = wait_for_six(wake_told, ms)
    in
        true
    end
end

fun waits{k:nat} .<k>. (left: int(k)): void =
    if left = 0 then
        ()
    else let
        val count = number_read()
        val wake = number_read()
        val ms = number_read()
    in
        if step(count, wake, ms) then
            waits(left - 1)
        else
            ()
    end

implement main0() = let
    val () = stop_signal_watch()
    val () = println!("watching")
    val () = fileref_flush(stdout_ref)
in
    waits(100)
end
