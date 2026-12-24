(* os/threads.sats over the threads and the clocks of Windows. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/threads.sats"
staload "os_win/handle.sats"
staload "os_win/base/numbers.sats"
staload "os_win/base/process_c.sats"
#include "foundation/checked_ix.hats"

(* ---- Clocks ------------------------------------------------------------------------- *)

(* The two calls cannot fail on a system the program runs on, and a count that stayed 0 reads as 0. *)
implement monotonic_time() = let
    var rate: AnyLong = 0LL
    var count: AnyLong = 0LL
    (* cannot fail *)
    val _ = os_counter_rate(rate)
    (* cannot fail *)
    val _ = os_counter(count)
in
    ticks_as_nanoseconds(count, rate)
end

(* A time of a thread, in ticks of 100 ns; one that no run reaches counts as 0. *)
typedef ThreadTicks = [t:nat | t <= 1152921504606846976] llint(t)

fn ticks_in(time: &ThreadTime):<> ThreadTicks = let
    val high = word_number(time.dwHighDateTime)
    val low = word_number(time.dwLowDateTime)
in
    if high < 268435456LL then
        high * 4294967296LL + low
    else
        0LL
end

macdef TICKS_IN_SECOND = 10000000LL

fn times_of{l:addr}(held: !Held(l) | thread: ptr(l)):<!ref> Nanoseconds = let
    var made: ThreadTime?
    var ended: ThreadTime?
    var inside: ThreadTime?
    var outside: ThreadTime?
in
    if os_thread_times(held | thread, made, ended, inside, outside) != 0 then let
        prval () = opt_unsome(made)
        prval () = opt_unsome(ended)
        prval () = opt_unsome(inside)
        prval () = opt_unsome(outside)
        val used = ticks_as_nanoseconds(ticks_in(inside) + ticks_in(outside), TICKS_IN_SECOND)
        prval () = topize(made)
        prval () = topize(ended)
        prval () = topize(inside)
        prval () = topize(outside)
    in
        used
    end else let
        prval () = opt_unnone(made)
        prval () = opt_unnone(ended)
        prval () = opt_unnone(inside)
        prval () = opt_unnone(outside)
    in
        0LL
    end
end

(* A timer is the number of the thread, and stands for it as long as it runs. *)
implement thread_time(timer) =
    if timer = 0LL then
        0LL
    else let
        val number = g0int2uint_int_uint(int_of_llint(timer))
        val (opened | thread) = os_thread_open(THREAD_QUERY_LIMITED_INFORMATION, 0, number)
    in
        if thread > the_null_ptr then let
            prval Some_v(held) = opened
            val used = times_of(held | thread)
            (* the handle is gone whatever it answers *)
            val _ = os_thread_close(held | thread)
        in
            used
        end else let
            prval None_v() = opened
        in
            0LL
        end
    end

(* ---- Waiting ------------------------------------------------------------------------ *)

implement thread_yield() = let
    (* whether another thread had the processor is not asked *)
    val _ = os_yield()
in
end

(* Sleep counts in milliseconds and rounds up to the step of the system's clock, 15.6 of them. *)
fn whole_milliseconds(microseconds: Nat):<> Nat = let
    val milliseconds = microseconds / 1000
in
    if microseconds = 0 then
        0
    else if milliseconds < 2147483647 then
        milliseconds + 1
    else
        milliseconds
end

fn slept(microseconds: Nat):<!wrt> [r:int | ~1 <= r; r <= 0] int(r) = let
    val () = os_sleep(i2u(whole_milliseconds(microseconds)))
in
    0
end

fn timer_waited{l:addr}(held: !Held(l) | timer: ptr(l), microseconds: Nat):<!wrt> bool = let
    (* a time below 0 is one from now on, in ticks of 100 ns *)
    var due: AnyLong = 0LL - llint_of_any_int(microseconds) * 10LL
in
    if int_word(os_timer_set(held | timer, due, 0, the_null_ptr, the_null_ptr, 0)) = 0 then
        false
    else
        os_wait_one(held | timer, INFINITE) = WAIT_OBJECT_0
end

implement thread_pause(microseconds) = let
    val (made | timer) = os_timer_new(
        the_null_ptr,
        the_null_ptr,
        CREATE_WAITABLE_TIMER_HIGH_RESOLUTION,
        g0uint_lor(TIMER_MODIFY_STATE, SYNCHRONIZE)
    )
in
    if timer > the_null_ptr then let
        prval Some_v(held) = made
        val waited = timer_waited(held | timer, microseconds)
        (* the handle is gone whatever it answers *)
        val _ = os_close(held | timer)
    in
        if waited then 0 else slept(microseconds)
    end else let
        prval None_v() = made
    in
        slept(microseconds)
    end
end

(* ---- Threads ------------------------------------------------------------------------ *)

(* The bytes of a thread's stack, as on the other systems. Only the pages that are used take memory. *)
#define THREAD_STACK_BYTES 8388608

(* The number of the new thread as a timer; one that is no int by its value is one by its bits. *)
fn timer_of(number: uint):<> ThreadTimer = llint_of_any_int(int_word(g0uint2int_uint_int(number)))

(* The handle of a thread is not kept: the thread runs on without one. *)
implement thread_start(body, word, timer) = let
    var number: uint?
    val (made | thread) = os_thread_new(
        the_null_ptr,
        i2sz(THREAD_STACK_BYTES),
        body,
        word,
        STACK_SIZE_PARAM_IS_A_RESERVATION,
        number
    )
in
    if thread > the_null_ptr then let
        prval () = opt_unsome(number)
        prval Some_v(held) = made
        val () = timer := timer_of(number)
        prval () = opt_some(timer)
        (* the handle is gone whatever it answers *)
        val _ = os_close(held | thread)
    in
        ThreadStarted()
    end else let
        prval () = opt_unnone(number)
        prval None_v() = made
        prval () = opt_none(timer)
    in
        ThreadRefused()
    end
end

implement thread_start_detached(body, word) = let
    var timer: ThreadTimer?
in
    case+ thread_start(body, word, timer) of
    | ThreadStarted() => let
            prval () = opt_unsome(timer)
            prval () = topize(timer)
        in
            ThreadStarted()
        end
    | ThreadRefused() => let
            prval () = opt_unnone(timer)
        in
            ThreadRefused()
        end
end
