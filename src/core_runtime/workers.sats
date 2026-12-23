(* Worker pool for CPU-heavy, side-effect-free jobs (line shaping, search),
   implemented in ATS2 by core_runtime/kernel/workers.dats over the root cells
   and locks of kernel/kernel.cats.

   Lifetime: created once (text engine startup) and kept until the process
   exits; no thread is created or destroyed afterwards.

   Placement: one worker per physical core (SMT siblings are not cores), at most
   AUTO_WORKERS_MAX (4, measured) when sized automatically, each
   pinned to its core's logical CPUs. Cores sharing the main thread's L3 come
   first, then the rest; the main thread's own core is left out. The pool is
   capped by the affinity mask and the cgroup CPU quota.

   Load: workers_active() samples /proc/stat at most every 250 ms and leaves
   out workers whose core is busy with other programs (own worker CPU time
   excluded). Idle workers steal queued jobs from other workers' rings.

   Chunks: workers_chunk_bytes() is half of a worker's share of its core's L2.

   Rings: each worker has a job ring (main -> workers, its owner and the thieves
   take the oldest job) and one result ring per kind (worker -> main). Every ring
   has its own mutex, on one cache line with the indices it protects, and is
   read and written only under it. An idle worker sleeps on a condition tied to
   the lock of its job ring; a submit wakes the worker it submits to.

   Payloads are owned ATS boxes; ownership moves with the payload (the typed
   submit/take wrappers of each job kind).

   Configuration: the kernel reads no environment. The shell reads the variables once
   (core_runtime/worker_config.sats) and hands a WorkerConfig to workers_configure;
   ANTHRACITE_WORKERS=<n> is a forced pool size (0 disables the pool). *)
%{#
#include "core_runtime/kernel/kernel.cats"
%}

staload "flag.sats"
staload "foundation/arith.sats"

(* A worker of the pool by its number: at most POOL_MAX = 32 (kernel/workers.dats). The pool may
   hold fewer; it answers for a worker it did not start as if it had no ring. *)
typedef WorkerIx = natLt(32)
typedef WorkerCount = natLte(32)
(* Jobs waiting in one ring: at most its 256 slots (kernel/workers.dats, RING_SLOTS). *)
typedef RingDepth = natLte(256)
(* A chunk of the running search and a count of them: at most SEARCH_PLAN_CHUNKS = 4096. *)
typedef SearchChunk = natLt(4096)
typedef SearchChunkCount = natLte(4096)

(* The pool's configuration. The pool size, jitter and counters take effect only when
   the pool has not started yet (workers_ensure starts it once); wrap and search may be
   switched at any time from the main thread. Not configured: the pool size is
   automatic, jitter and counters off, parallel wrap on, parallel search off (sequential is faster, kural 10). *)
macdef WORKER_POOL_LIMIT = 32

typedef WorkerConfig = @{
    size_auto = bool, (* true: one worker per free physical core, at most 4 *)
    size = [n:nat |
        n <= 32
    ] int(n), (* the forced worker count when not size_auto; 0 disables the pool *)
    jitter = bool, (* random short delays before jobs (tests) *)
    counters = bool, (* per-worker hardware counters *)
    wrap = bool, (* background line shaping on the workers *)
    search = bool (* vault search on the workers *)
}

fun workers_configure(config: WorkerConfig):<1> void
(* Switch only the parallel wrap / search of the current configuration (main thread). *)
fun workers_set_wrap(on: Toggle):<!wrt> void
fun workers_set_search(on: Toggle):<!wrt> void
(* How many search jobs may run at once (main thread): 0 sets no limit. *)
fun workers_set_search_limit(
    limit: natLte(I32_MAX)
):<!wrt> void = "ext#anth_workers_set_search_limit"
fun search_worker_limit():<!ref> natLte(I32_MAX) = "ext#anth_search_worker_limit"
(* The cores the pool found on this machine, 0 before it started. *)
fun workers_host_cores():<!ref> WorkerCount = "ext#anth_workers_host_cores"
(* The same for a caller that is not ATS (the C stress test): size < 0 is automatic,
   a size above WORKER_POOL_LIMIT is refused: false, and the configuration stays as it was; flags are
   0 or not 0. *)
fun workers_configure_flat(
    size: int,
    jitter: int,
    counters: int,
    wrap: int,
    search: int
):<1> bool = "ext#anth_workers_configure"

macdef WORKER_JOB_WRAP = 0
macdef WORKER_JOB_SEARCH = 1

fun workers_ensure():<1> WorkerCount = "ext#anth_workers_ensure"
(* The workers of the pool (kernel/workers.dats, pool_count). *)
fun workers_count():<!ref> WorkerCount = "ext#anth_workers_count"
fun workers_active():<1> WorkerCount = "ext#anth_workers_active"
fun workers_is_active(worker: WorkerIx):<1> bool = "ext#anth_workers_is_active"
(* Half of the smallest L2 share of a started worker, at most half of the default L2 (1 MiB). *)
fun workers_chunk_bytes():<!ref> [c:int | 1 <= c; c <= 524288] int(c) = "ext#anth_workers_chunk_bytes"
fun workers_has_room(worker: WorkerIx):<!ref,!wrt> bool = "ext#anth_workers_has_room"
(* The jobs waiting in the worker's ring, 0 for a worker that is not started. *)
fun workers_queued(worker: WorkerIx):<!ref> RingDepth = "ext#anth_workers_queued"

(* A job kind: WORKER_JOB_WRAP or WORKER_JOB_SEARCH. *)
typedef WorkerKind = natLt(2)

fun workers_has_result(
    worker: WorkerIx,
    kind: WorkerKind
):<!ref,!wrt> bool = "ext#anth_workers_has_result"
(* Raw transfer (main thread). The pool moves a box as an opaque pointer, and each step hands one box
   in and one out, so none is lost or made up: submit answers `sent` when the job is in the ring, or
   the job itself when it is not (no such worker, or no room); take answers the oldest result, or
   `none` when there is none. The typed transfers (ui_workspace/workers/worker_jobs.sats) bind the same
   two functions: there `sent` and `none` are empty values and the type of the answer says which one
   came back. *)
fun workers_submit(
    worker: WorkerIx,
    kind: WorkerKind,
    job: ptr,
    sent: ptr
):<!ref,!wrt> ptr = "ext#anth_workers_submit"
fun workers_take(
    worker: WorkerIx,
    kind: WorkerKind,
    none: ptr
):<!ref,!wrt> ptr = "ext#anth_workers_take"
(* The number of a new build: it differs from every one of the last 2^31 handed out. *)
fun visual_next_build():<!wrt> Nat = "ext#anth_visual_next_build"
(* Background line-shaping dispatch record (main thread only): the build being shaped, the line its
   sweep starts at and how many lines of the sweep were visited (the cursor). wrap_plan starts the
   record over for a build it does not hold and answers its cursor. *)
fun wrap_plan(document: ptr, build: Nat, start: Sz):<!ref,!wrt> Sz = "ext#anth_wrap_plan"
fun wrap_set_cursor(cursor: Sz):<!wrt> void = "ext#anth_wrap_set_cursor"
fun wrap_start():<!ref> Sz = "ext#anth_wrap_start"
(* An active worker with ring room and fewer than `cap` queued jobs (0..31), or ~1 when none qualifies. *)
fun wrap_pick_worker(
    cap: RingDepth
):<1> [r:int | r >= ~1; r < 32] int(r) = "ext#anth_wrap_pick_worker"
fun workers_pick(cap: RingDepth):<1> [r:int | r >= ~1; r < 32] int(r) = "ext#anth_workers_pick"
fun wrap_sent(worker: WorkerIx):<!ref,!wrt> void = "ext#anth_wrap_sent"
fun wrap_received(worker: WorkerIx):<!ref,!wrt> void = "ext#anth_wrap_received"
fun wrap_outstanding():<!ref> Nat = "ext#anth_wrap_outstanding"
fun wrap_disable():<!wrt> void = "ext#anth_wrap_disable"
fun wrap_enabled():<1> bool = "ext#anth_wrap_enabled"

(* Running parallel search plan (main thread only). At most SEARCH_PLAN_CHUNKS
   chunks: the planner stops opening chunks there (the last one grows). *)
macdef SEARCH_PLAN_CHUNKS = 4096

(* A new run of at most capacity chunks; its generation. *)
fun search_begin(capacity: Sz):<!ref,!wrt> Nat = "ext#anth_search_begin"
fun search_plan_push(first_file: Sz):<!ref,!wrt> void = "ext#anth_search_plan_push"
fun search_plan_close(files: Sz):<!ref,!wrt> void = "ext#anth_search_plan_close"
fun search_generation():<!ref> Nat = "ext#anth_search_generation"
fun search_active():<!ref> bool = "ext#anth_search_active"
fun search_finish():<!wrt> void = "ext#anth_search_finish"
fun search_chunks():<!ref> SearchChunkCount = "ext#anth_search_chunks"
(* The first file of a chunk; of the chunk after the last one, the file count. ~1 when the plan holds
   no file number there. *)
fun search_first(
    chunk: SearchChunkCount
):<!ref> [f:int | ~1 <= f; f <= SZ_MAX] int(f) = "ext#anth_search_first"
fun search_dispatched():<!ref> SearchChunkCount = "ext#anth_search_dispatched"
fun search_set_dispatched(n: SearchChunkCount):<!wrt> void = "ext#anth_search_set_dispatched"
fun search_merged():<!ref> SearchChunkCount = "ext#anth_search_merged"
fun search_set_merged(n: SearchChunkCount):<!wrt> void = "ext#anth_search_set_merged"
fun search_has_parked(chunk: SearchChunk):<!ref> bool = "ext#anth_search_has_parked"
(* As submit and take: park answers `parked`, or the result itself when the plan has no such chunk or
   its slot is taken; unpark answers the parked result, or `none`. *)
fun search_park_raw(
    chunk: SearchChunk,
    result: ptr,
    parked: ptr
):<!ref,!wrt> ptr = "ext#anth_search_park"
fun search_unpark_raw(chunk: SearchChunk, none: ptr):<!ref,!wrt> ptr = "ext#anth_search_unpark"
fun search_parallel_enabled():<1> bool = "ext#anth_search_parallel_enabled"
fun search_sent():<!ref,!wrt> void = "ext#anth_search_sent"
fun search_got():<!ref,!wrt> void = "ext#anth_search_got"
fun search_inflight():<!ref> Nat = "ext#anth_search_inflight"

(* Pool sums: 0 jobs, 1 steals, 2 busy ns, 3 cycles, 4 instructions, 5 cache misses. *)
macdef WORKER_TOTAL_JOBS = 0
macdef WORKER_TOTAL_STEALS = 1
macdef WORKER_TOTAL_BUSY_NS = 2
macdef WORKER_TOTAL_CYCLES = 3
macdef WORKER_TOTAL_INSTRUCTIONS = 4
macdef WORKER_TOTAL_CACHE_MISSES = 5

typedef WorkerTotal = natLt(6)

fun workers_total(field: WorkerTotal):<!ref> llint = "ext#anth_workers_total"
(* Worker thread entry (pthread start routine). An index outside [0, POOL_MAX) ends the thread at
   once: no lock, ring or counter is touched. *)
fun worker_main(index: ptr):<1> ptr = "ext#anth_worker_main"
