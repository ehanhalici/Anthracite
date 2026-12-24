(* What a program needs of the operating system to open a window and draw in it, as little as will do: a machine of one
   core, no counters, no arguments, no ask to end. It stands in for src/os_win in the tests of the window while that has no
   base directory; the tests link it only then. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/doc_pixel.sats"
staload "os/counters.sats"
staload "os/log_out.sats"
staload "os/machine.sats"
staload "os/memory.sats"
staload "os/process.sats"
staload "os/stop_signal.sats"
staload "os/threads.sats"
staload "os_win/wait.sats"
staload "win_win32/window_c.sats"
staload "win_win32/stand_in_airlock.sats"

(* ---- Memory ---- *)

fn bytes_of{n:nat}(n: llint(n)):<> ullint = g0int2uint_llint_ullint(n)

implement memory_reserve{n}(bytes, range) = let
    val at = VirtualAlloc(the_null_ptr, bytes_of(bytes), MEM_RESERVE, PAGE_NOACCESS)
in
    if ptr_is_null(at) then let
        prval () = opt_none(range)
    in
        MemoryRefused()
    end else let
        val () = range := @{start = at, bytes = bytes}
        prval () = opt_some(range)
    in
        MemoryGiven()
    end
end

(* The address that many bytes on. *)
fn address_after{n:nat}(start: ptr, offset: llint(n)):<!wrt> ptr = let
    var word: PointerWord
    val () = word.Alignment := 0ull
    val () = word.Buffer := start
    val () = word.Alignment := word.Alignment + bytes_of(offset)
in
    word.Buffer
end

implement memory_commit(range, offset, bytes) = let
    val at = address_after(range.start, offset)
    val given = VirtualAlloc(at, bytes_of(bytes), MEM_COMMIT, PAGE_READWRITE)
in
    if ptr_is_null(given) then
        MemoryRefused()
    else
        MemoryGiven()
end

implement memory_release(range) = let
    val _ = VirtualFree(range.start, 0ull, MEM_RELEASE)
in
end

implement memory_prefer_large_pages(range, offset, bytes) = ()

implement memory_prefer_small_pages(range, offset, bytes) = ()

implement memory_make_resident(range, offset, bytes) = ()

implement memory_of_machine() = 0LL

(* ---- Threads and time ---- *)

fn started(body: ThreadBody, word: ptr):<!wrt> bool =
    ptr_isnot_null(CreateThread(the_null_ptr, 8388608ull, body, word, 0u, the_null_ptr))

implement thread_start(body, word, timer) =
    if started(body, word) then let
        val () = timer := 0LL
        prval () = opt_some(timer)
    in
        ThreadStarted()
    end else let
        prval () = opt_none(timer)
    in
        ThreadRefused()
    end

implement thread_start_detached(body, word) =
    if started(body, word) then
        ThreadStarted()
    else
        ThreadRefused()

implement thread_time(timer) = 0LL

implement monotonic_time() = ticks() * 1000000LL

implement thread_yield() = let
    val _ = SwitchToThread()
in
end

fn paused(microseconds: Nat):<!wrt> void = Sleep(g0int2uint_int_uint(microseconds / 1000 + 1))

implement thread_pause(microseconds) = let
    val () = paused(microseconds)
in
    0
end

(* ---- The machine ---- *)

implement machine_survey() = @{cores = 0, allowed = 0, quota = QuotaRead()}

implement machine_cache_share(i) = 262144

implement machine_pin_self(i) = ()

implement machine_load_read() = false

implement machine_core_load(i) = @(0LL, 0LL)

implement machine_load_keep() = ()

implement counter_open(event) = ~1

implement counter_start(counter) = ()

implement counter_stop(counter) = ()

implement counter_value(counter) = 0LL

(* ---- The process ---- *)

implement argument_count() = 0

implement argument_at(i) = ""

implement environment_value(name) = stropt_none()

implement mono_ns() = ticks() * 1000000LL

implement pause_microseconds(us) = let
    val () = paused(us)
in
    0
end

implement resident_kb() = 0

implement stop_signal_watch() = ()

implement stop_signal_came() = false

implement stop_wake() = the_null_ptr

(* ---- The log ---- *)

implement log_out_take() = stream_taken(stderr_ref)

implement log_out_give(held | (**) ) = stream_given(held | stderr_ref)

implement log_out_is_terminal(held | (**) ) = false

implement log_out_write{l}{n,o,k}(held, bytes | start, count) =
    sz2i(stream_write{l}{n,o,k}(held, bytes | start, i2sz(1), i2sz(count), stderr_ref))
