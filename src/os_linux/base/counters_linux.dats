(* os/counters.sats over the performance events of Linux. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/counters.sats"
staload "os_linux/base/machine_io_c.sats"
#include "foundation/checked_ix.hats"

fn event_number(event: CounterEvent):<> HardwareEvent =
    case+ event of
    | CountCycles() => PERF_COUNT_HW_CPU_CYCLES
    | CountInstructions() => PERF_COUNT_HW_INSTRUCTIONS
    | CountCacheMisses() => PERF_COUNT_HW_CACHE_MISSES

(* Of the calling thread (0), on every processor (~1), in no group (~1). *)
implement counter_open(event) = let
    var asked: CounterAsked?
    val () = os_counter_asked(asked, event_number(event))
    val fd =
        int_word(g0int2int_lint_int(os_perf_event_open(SYS_perf_event_open, asked, 0, ~1, ~1, 0UL)))
in
    if fd >= 0 then fd else ~1
end

implement counter_start(counter) = let
    (* no error: the descriptor is a counter's *)
    val _ = os_counter_request(counter, PERF_EVENT_IOC_ENABLE, 0)
in
end

implement counter_stop(counter) = let
    (* no error: the descriptor is a counter's *)
    val _ = os_counter_request(counter, PERF_EVENT_IOC_DISABLE, 0)
in
end

(* A count is one word of 64 bits; one of 2^63 and more, which no run reaches, reads as 0. *)
implement counter_value(counter) = let
    var count: Long = 0LL
    val got = int_word(g0int2int_ssize_int(os_read_count(counter, count, sizeof<Long>)))
in
    if got <> 8 then
        0LL
    else if count < 0LL then
        0LL
    else
        count
end
