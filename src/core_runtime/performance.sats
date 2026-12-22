#include "core_runtime/performance_ids.h"

%{#
#include "core_runtime/kernel/kernel.cats"
%}

staload "foundation/instant.sats"

(* A counter and a phase of performance_ids.h. *)
typedef PerfCounter = [k:nat | k < PERF_COUNTER_COUNT] int(k)
typedef PerfPhase = [k:nat | k < PERF_PHASE_COUNT] int(k)
typedef PerfAmount = [n:int | n >= ~1] int(n)

(* Optional telemetry, implemented in ATS2 by core_runtime/kernel/thread_stats.dats.
   No ownership or algorithmic decisions depend on it. *)
(* 1 counts, 0 does not. *)
fun performance_enable(enabled: natLte(1)):<!wrt> void = "ext#anth_performance_enable"
fun performance_reset():<!ref,!wrt> void = "ext#anth_performance_reset"
(* amount more of a counter; nothing for an amount of 0, or ~1 (a read that failed). *)
fun performance_note(key: PerfCounter, amount: PerfAmount):<!ntm,!ref,!wrt> void
(* The same for a caller that is not ATS (the C contract tests): a key that names no counter and an
   amount below 1 add nothing. *)
fun performance_note_flat(key: int, amount: int):<!ntm,!ref,!wrt> void = "ext#anth_performance_note"

(* amount more of a counter in one step: the shell publishing a tally counted elsewhere
   (core_runtime/work_publish.sats); 0 adds nothing. *)
fun performance_note_total(key: PerfCounter, amount: uint):<!ntm,!ref,!wrt> void
fun performance_value(key: PerfCounter):<!ref> ullint
(* The same for a caller that is not ATS: 0 for a key that names no counter. *)
fun performance_value_flat(key: int):<!ref> ullint = "ext#anth_performance_value"
(* The calling thread's own count of a counter (its row only; no other thread writes it). *)
fun performance_here(key: PerfCounter):<!ntm,!ref,!wrt> [n:nat] int(n) = "ext#anth_performance_here"

(* A phase start and end. The perf layer reads the monotonic clock itself (main thread
   only, profiling on); the caller passes only the phase and the mark, so core code that
   times a phase reads no clock and decides nothing on it. Off: no clock read, mark 0. A mark
   is the monotonic clock as an Instant (foundation/instant.sats), so the phase timer's
   elapsed time is proven 64-bit arithmetic. *)
typedef PerfMark = [t:nat | t <= INSTANT_MAX] llint(t)

fun performance_mark():<!ref,!wrt> PerfMark
fun performance_mark_end(phase: PerfPhase, t0: PerfMark):<!ref,!wrt> void
fun performance_phase_total(phase: PerfPhase):<!ref> ullint = "ext#anth_perf_phase_total"
fun performance_phase_count(phase: PerfPhase):<!ref> ullint = "ext#anth_perf_phase_count"
fun performance_phase_max(phase: PerfPhase):<!ref> ullint = "ext#anth_perf_phase_max"
fun performance_runtime_init():<> void = "mac#anth_perf_runtime_init"
fun performance_set_sample_tag(tag: int):<!wrt> void = "ext#anth_perf_set_sample_tag"
