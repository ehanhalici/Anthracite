(* os/threads.sats over the threads and the clocks of POSIX. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/threads.sats"
staload "os_posix/base/process_c.sats"
#include "foundation/checked_ix.hats"

(* ---- Clocks ------------------------------------------------------------------------- *)

(* The seconds whose nanoseconds a long holds with a last part of one: 292 years, held there (clamp). *)
stadef SECONDS_MAX = 9223372035

macdef SECONDS_MAX = 9223372035LL

(* A clock shows no time below 0, and less than a second in tv_nsec: another word counts as 0. *)
fn nanoseconds_in(time: &ClockTime):<> Nanoseconds = let
    val seconds = time.tv_sec
    val part = time.tv_nsec
    val whole = (
        if seconds < 0LL then
            0LL
        else if seconds <= SECONDS_MAX then
            seconds
        else
            SECONDS_MAX
    ): [s:nat | s <= SECONDS_MAX] llint(s)
    val part = (
        if part < 0LL then
            0LL
        else if part < 1000000000LL then
            part
        else
            0LL
    ): [p:nat | p < 1000000000] llint(p)
in
    whole * 1000000000LL + part
end

(* What the clock shows, 0 when it cannot be read. *)
fn clock_shows(clock: ClockNumber):<!ref> Nanoseconds = let
    var time: ClockTime?
in
    if os_clock_gettime(clock, time) = 0 then let
        prval () = opt_unsome(time)
        val shown = nanoseconds_in(time)
        prval () = topize(time)
    in
        shown
    end else let
        prval () = opt_unnone(time)
    in
        0LL
    end
end

implement monotonic_time() = clock_shows(CLOCK_MONOTONIC)

implement thread_time(timer) =
    if timer = 0LL then
        0LL
    else
        clock_shows(int_of_llint(timer))

(* ---- Waiting ------------------------------------------------------------------------ *)

implement thread_yield() = let
    (* no error: every system lets a thread offer its processor *)
    val _ = os_yield()
in
end

implement thread_pause(microseconds) = let
    var length: ClockTime?
    val () = length.tv_sec := llint_of_any_int(microseconds / 1000000)
    val () = length.tv_nsec := llint_of_any_int(microseconds % 1000000 * 1000)
in
    if int_word(os_nanosleep(length, the_null_ptr)) = 0 then
        0
    else
        ~1
end

(* ---- Threads ------------------------------------------------------------------------ *)

(* The clock of the thread's own time, 0 for none: 0 is the number of the wall clock, never a thread's. *)
fn timer_of(thread: PosixThread):<!wrt> ThreadTimer = let
    var clock: ClockNumber?
in
    if os_thread_clock(thread, clock) = 0 then let
        prval () = opt_unsome(clock)
        val timer = g1int2int_int_llint(clock)
        prval () = topize(clock)
    in
        timer
    end else let
        prval () = opt_unnone(clock)
    in
        0LL
    end
end

(* The bytes of a thread's stack. Said here, for what a system gives unasked differs: 8 MiB with glibc, or what
   the shell's limit says, 128 KiB with musl. Only the pages that are used take memory. *)
#define THREAD_STACK_BYTES 8388608

(* The attributes of the threads that are made here; false when the system does not give them. *)
fn attributes_made(
    attributes: &ThreadAttributes? >> opt(ThreadAttributes, b)
):<!wrt> #[b:bool] bool(b) =
    if os_attributes_init(attributes) = 0 then let
        prval () = opt_unsome(attributes)
    in
        if os_attributes_stack(attributes, i2sz(THREAD_STACK_BYTES)) = 0 then let
            prval () = opt_some(attributes)
        in
            true
        end else let
            (* no error: the attributes were made above *)
            val _ = os_attributes_destroy(attributes)
            prval () = opt_none(attributes)
        in
            false
        end
    end else let
        prval () = opt_unnone(attributes)
        prval () = opt_none(attributes)
    in
        false
    end

(* A thread with these attributes, which runs for as long as the program does; timer is written when it
   started. *)
fn start_lasting(
    attributes: &ThreadAttributes,
    body: ThreadBody,
    word: ptr,
    timer: &ThreadTimer? >> opt(ThreadTimer, b)
):<!wrt> #[b:bool] ThreadAnswer(b) = let
    var thread: PosixThread?
in
    if os_thread_create(thread, attributes, body, word) = 0 then let
        prval () = opt_unsome(thread)
        val () = timer := timer_of(thread)
        prval () = topize(thread)
        prval () = opt_some(timer)
    in
        ThreadStarted()
    end else let
        prval () = opt_unnone(thread)
        prval () = opt_none(timer)
    in
        ThreadRefused()
    end
end

implement thread_start(body, word, timer) = let
    var attributes: ThreadAttributes?
in
    if attributes_made(attributes) then let
        prval () = opt_unsome(attributes)
        val answer = start_lasting(attributes, body, word, timer)
        (* no error: the attributes were made above *)
        val _ = os_attributes_destroy(attributes)
    in
        answer
    end else let
        prval () = opt_unnone(attributes)
        prval () = opt_none(timer)
    in
        ThreadRefused()
    end
end

(* A thread that may be gone when this returns: nothing is asked of it. *)
fn start_passing(
    attributes: &ThreadAttributes,
    body: ThreadBody,
    word: ptr
):<!wrt> [b:bool] ThreadAnswer(b) = let
    var thread: PosixThread?
in
    if os_thread_create(thread, attributes, body, word) = 0 then let
        prval () = opt_unsome(thread)
        prval () = topize(thread)
    in
        ThreadStarted()
    end else let
        prval () = opt_unnone(thread)
    in
        ThreadRefused()
    end
end

implement thread_start_detached(body, word) = let
    var attributes: ThreadAttributes?
in
    if attributes_made(attributes) then let
        prval () = opt_unsome(attributes)
        (* no error: the state is one of the two there are *)
        val _ = os_attributes_detached(attributes, PTHREAD_CREATE_DETACHED)
        val answer = start_passing(attributes, body, word)
        (* no error: the attributes were made above *)
        val _ = os_attributes_destroy(attributes)
    in
        answer
    end else let
        prval () = opt_unnone(attributes)
    in
        ThreadRefused()
    end
end
