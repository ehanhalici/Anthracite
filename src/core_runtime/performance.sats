#include "core_runtime/performance_ids.h"

%{#
#include "core_runtime/kernel/kernel.cats"
%}

staload "foundation/instant.sats"

(* Optional telemetry, implemented in ATS2 by core_runtime/kernel/thread_stats.dats.
   No ownership or algorithmic decisions depend on it. *)
fun performance_enable(enabled: int): void = "ext#anth_performance_enable"
fun performance_reset(): void = "ext#anth_performance_reset"
fun performance_note(key: int, amount: int): void = "ext#anth_performance_note"
fun performance_value(key: int): ullint = "ext#anth_performance_value"
(* The calling thread's own count of a counter (its row only; no other thread writes it). *)
fun performance_here(key: int): [n:nat] int(n) = "ext#anth_performance_here"
(* A phase start/end measured on the time source the shell handed down (foundation/instant.sats):
   the caller is core code that must not read the clock. Off: no call to the clock, 0. *)
fun performance_mark(clock: Clock): lint
fun performance_mark_end(clock: Clock, phase: int, t0: lint): void
fun performance_phase_total(phase: int): ullint = "ext#anth_perf_phase_total"
fun performance_phase_count(phase: int): ullint = "ext#anth_perf_phase_count"
fun performance_phase_max(phase: int): ullint = "ext#anth_perf_phase_max"
fun performance_runtime_init(): void = "mac#anth_perf_runtime_init"
fun performance_runtime_dump(tag: string): void = "mac#anth_perf_runtime_dump"
fun performance_set_sample_tag(tag: int): void = "ext#anth_perf_set_sample_tag"
