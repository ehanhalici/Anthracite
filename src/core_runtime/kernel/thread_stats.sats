(* Per-thread statistics rows (ATS2; the storage and atomics are the macros of
   kernel.cats). Each thread writes only its own row: a cache-line-aligned
   block of 64-bit words, so counting never touches another core's line.
   Reads sum every claimed row. Exported for the C ABI (Buf accounting in
   mem.dats, the developer-only sampler). *)
%{#
#include "core_runtime/kernel/kernel.cats"
%}

staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "core_runtime/performance.sats"

#define STATS_SLOTS 128
#define STATS_WORDS 40
#define PHASE_SLOTS 64
typedef stats_slot = natLt(STATS_SLOTS)

(* Row of the calling thread; claimed on first use. *)
fun thread_stats_slot():<!ntm,!ref,!wrt> stats_slot = "ext#anth_thread_stats_slot"
fun thread_stats_claimed():<!ref> natLte(STATS_SLOTS)
(* The thread that asks first is the main thread (the process starts on it;
   the worker pool claims it before starting any worker). *)
fun thread_is_main():<!ref,!wrt> bool = "ext#anth_thread_is_main"
(* performance_value for the developer-only sampler (perf_sampler.c), which walks the counters. *)
fun performance_sum(key: PerfCounter):<!ref> ullint = "ext#anth_performance_sum"
(* Buf accounting: bytes are charged to the allocating thread; a free lowers
   the owner's live bytes, whichever thread frees. thread_stats_freed is called
   right after the block went back to the arena, on the freeing thread: the
   owner is the one arena_freed_slot recorded for that free. mem_live is the
   calling thread's own live bytes. *)
fun thread_stats_alloc(n: Sz):<!ntm,!ref,!wrt> void = "ext#anth_mem_alloc"
fun thread_stats_freed(n: Sz):<!ntm,!ref,!wrt> void = "ext#anth_mem_freed"
(* The live-byte release of typed arrays (mem_array.hats): they count in mem_live but not in the
   Buf allocation counters (allocs, frees, PERF_ALLOC_CALLS and PERF_ALLOC_BYTES), so the
   performance budgets keep measuring Buf allocations. *)
fun thread_stats_release(n: Sz):<!ntm,!ref,!wrt> void
(* The calling thread's live bytes, held to the int range: typed where the row words are read, so a
   reader handles a negative count (a broken producer) on its own branch, with no range gate. *)
fun thread_stats_live():<!ntm,!ref,!wrt> [v:int | ~2147483648 <= v; v <= 2147483647] int(v) = "ext#anth_mem_live"
fun thread_stats_live_total():<!ref> llint = "ext#anth_stats_live_bytes"
(* The monotonic clock as an Instant, for the kernel's own telemetry and pacing (the phase timers
   here, the worker pool's busy time, load window and jitter seed); the core reads time only
   through src/ingress. *)
fun kernel_clock_now():<!ref> Instant
