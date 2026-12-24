(* Worker pool (see core_runtime/workers.sats), pure ATS2 over the root cells,
   locks and atomics of kernel.cats and the threads the system gives
   (os/threads.sats). Every worker, ring, slot, CPU, register and buffer index
   reaching a macro is a static natural number below its table size; syscall results are checked before use (open/read failures read
   as "no data", never as data). Each ring has its own mutex, on one cache line
   with the indices it protects. Shared-state budget per job: the lock of the
   job ring once by the main thread and once by the worker that claims it, the
   lock of the result ring once by each, and a wake only when the worker sleeps.
   Lock order: a thread holds at most one lock at a time, a ring's (a thief lets
   go of its own ring first) or the one of the pool's start, and none while it
   runs a job, waits for room, logs or stops the process. No system call is made
   under a ring's lock but the wait itself; the start reads the machine and
   creates the threads under its own, where a second starter waits for it. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict), and every
   + - * / % on llint (the 64-bit counters, clocks and tick sums) that its result fits 64 bits
   (arith64_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "flag.sats"
staload "core_runtime/workers.sats"
staload "os/machine.sats"
staload "os/threads.sats"
staload "core_runtime/kernel/thread_stats.sats"

%{^
#define ANTH_KERNEL_POOL_IMPL 1
#include "core_runtime/kernel/kernel.cats"
ANTH_KERNEL_POOL_ROOTS()
%}

#define POOL_MAX 32
(* The automatic pool size is one worker per free physical core, at most this many (kural 10,
   measured 2026-11-28 on 11 cores, `:5.0`): a 346 KB note wraps in the background in 2.43 s with
   4 workers vs 2.31 s with 11, with less total CPU (1.38 s vs 1.42 s) and a main-thread background
   frame p95 of 19 ms vs 29 ms (fewer results to splice); 1 worker 3.01 s, sequential 3.63 s. *)
#define AUTO_WORKERS_MAX 4
#define RING_SLOTS 256
#define RINGS 3
#define RING_JOBS 0
#define WSTATS 8
#define REGS 64
#define SEARCH_CHUNKS 4096
#define LOAD_SAMPLE_NS 250000000LL
#define DEFAULT_L2_BYTES 1048576
(* worker statistics words *)
#define STAT_JOBS 0
#define STAT_STEALS 1
#define STAT_BUSY_NS 2
#define STAT_SLEEPS 3
#define STAT_HW 4
(* registers: the first ones are written before any worker starts and read-only after (workers read
   them); the main thread's mutable registers start 32 words further (ANTH_MAIN_REGS), past the
   largest cache line. *)
#define REG_SLOTS 0
#define REG_JITTER 1
#define REG_COUNTERS 2
#define REG_FORCED 3
#define REG_COUNT 32
#define REG_LOAD_SAMPLED_AT 33
#define REG_ACTIVE_COUNT 34
#define REG_HOST_CORES 36
#define REG_WRAP_BUILD 40
#define REG_WRAP_START 41
#define REG_WRAP_CURSOR 42
#define REG_WRAP_TOTAL 43
#define REG_WRAP_DISABLED 44
#define REG_WRAP_OFF 45
#define REG_SEARCH_OFF 46
#define REG_SEARCH_LIMIT 47
#define REG_SEARCH_GENERATION 48
#define REG_SEARCH_ACTIVE 49
#define REG_SEARCH_CHUNKS 50
#define REG_SEARCH_CAPACITY 51
#define REG_SEARCH_DISPATCHED 52
#define REG_SEARCH_MERGED 53
#define REG_SEARCH_INFLIGHT 54
(* perf_event hardware configs: cycles, instructions, cache misses *)
#define HW_CYCLES 0
#define HW_INSTRUCTIONS 1
#define HW_CACHE_MISSES 3

typedef HwConfig = natLte(HW_CACHE_MISSES)

(* A worker's share of its L2 stays below 1 GiB (a chunk is half of it). *)
#define CHUNK_SHARE_MAX 1073741824

typedef wid = natLt(POOL_MAX)
typedef rid = natLt(RINGS)

(* What each register holds. Every register has one class, so it is written and read through the
   bindings of that class only (k_reg_* below): a read gives back the type of the writes
   (tools/lint/tcb.toml, c_cells_hold_their_writes), and 0, the start of the zeroed register file,
   belongs to every class. *)
stadef REG_IS_FLAG(i:int) =
    i == REG_JITTER
        || i == REG_COUNTERS
        || i == REG_WRAP_DISABLED
        || i == REG_WRAP_OFF
        || i == REG_SEARCH_OFF
        || i == REG_SEARCH_ACTIVE
stadef REG_IS_POOL(i:int) =
    i == REG_SLOTS || i == REG_COUNT || i == REG_ACTIVE_COUNT || i == REG_HOST_CORES
stadef REG_IS_CHUNKS(i:int) =
    i == REG_SEARCH_CHUNKS
        || i == REG_SEARCH_CAPACITY
        || i == REG_SEARCH_DISPATCHED
        || i == REG_SEARCH_MERGED
stadef REG_IS_LINE(i:int) = i == REG_WRAP_START || i == REG_WRAP_CURSOR
stadef REG_IS_TALLY(i:int) =
    i == REG_WRAP_TOTAL
        || i == REG_SEARCH_LIMIT
        || i == REG_SEARCH_GENERATION
        || i == REG_SEARCH_INFLIGHT
(* 0 or 1 *)
typedef RegFlag = [v:nat | v <= 1] llint(v)
(* A worker count *)
typedef RegPool = [v:nat | v <= POOL_MAX] llint(v)
(* The forced pool size + 1, 0 for automatic *)
typedef RegForced = [v:nat | v <= POOL_MAX + 1] llint(v)
(* A search chunk count *)
typedef RegChunks = [v:nat | v <= SEARCH_CHUNKS] llint(v)
(* A line of the wrap sweep, or a count of them *)
typedef RegLine = [v:nat | v <= SZ_MAX] llint(v)
(* A count of jobs in flight or of searches begun, or the search's job limit *)
typedef RegTally = [v:nat | v <= I32_MAX] llint(v)
(* The build number the wrap record holds: any int, only compared *)
typedef RegBuild = [v:int | I32_MIN <= v; v <= I32_MAX] llint(v)

(* ---- adaptor macros (kernel.cats) ---- *)
(* The permission to touch ring r of worker w: its lock is held. A linear proof, erased at compile
   time. Only the lock gives it (its constructor is not visible past this block) and only the unlock
   takes it back, so an access without the lock and a lock left held do not compile. That the mutex
   excludes the other threads, and that its unlock and the next lock order their reads and writes,
   is what POSIX states (tools/lint/tcb.toml, boundary_c and platform_libraries). *)
local
    dataview RingLocked(w:int,r:int) =
        | {w,r:int} RingLockedIntro(w, r) of ()

    dataview PoolStartLocked =
        | PoolStartLockedIntro of ()
in
    viewdef RingHeld(w:int,r:int) = RingLocked(w, r)
    (* The same for the pool's start: whether the pool runs. *)
    viewdef PoolStartHeld = PoolStartLocked
end

(* Taking and releasing a ring's lock leaves every cell of the program as it was: a look into a
   ring under its lock reads shared state (!ref) and writes none. *)
extern fun k_ring_lock{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r
):<!ref>(RingHeld(w, r) | void) = "mac#anth_k_ring_lock"
extern fun k_ring_unlock{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: RingHeld(w, r) | w: int w,
    r: int r
):<!ref> void = "mac#anth_k_ring_unlock"
(* Sleeps on worker w's condition: the lock of its job ring is let go while it sleeps and held again
   when it returns, so what was read under the lock before must be read again. *)
extern fun k_ring_wait{w:nat | w < POOL_MAX}(
    pf: !RingHeld(w, RING_JOBS) | w: int w
):<!ref,!wrt> void = "mac#anth_k_ring_wait"
(* Wakes worker w if it sleeps on its condition; called after the lock is released. *)
extern fun k_ring_wake{w:nat | w < POOL_MAX}(w: int w):<!wrt> void = "mac#anth_k_ring_wake"
extern fun k_head{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r
):<!ref> uint = "mac#anth_k_ring_head"
extern fun k_set_head{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r,
    v: uint
):<!wrt> void = "mac#anth_k_ring_set_head"
extern fun k_tail{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r
):<!ref> uint = "mac#anth_k_ring_tail"
extern fun k_set_tail{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r,
    v: uint
):<!wrt> void = "mac#anth_k_ring_set_tail"
(* The kind word of a slot: parsed where an entry is taken (ring_first). *)
extern fun k_slot_kind{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r,
    s: int s
):<!ref> int = "mac#anth_k_ring_kind"
extern fun k_set_slot_kind{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r,
    s: int s,
    v: WorkerKind
):<!wrt> void = "mac#anth_k_ring_set_kind"
extern fun k_slot_payload{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r,
    s: int s
):<!ref> ptr = "mac#anth_k_ring_payload"
extern fun k_set_slot_payload{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r,
    s: int s,
    p: ptr
):<!wrt> void = "mac#anth_k_ring_set_payload"
(* A worker's statistics words: counts, written only as Count64 (wstat_add, hw_publish). *)
extern fun k_wstat{w,f:nat | w < POOL_MAX; f < WSTATS}(
    w: int w,
    f: int f
):<!ref> Count64 = "mac#anth_k_wstat"
extern fun k_wstat_store{w,f:nat | w < POOL_MAX; f < WSTATS}(
    w: int w,
    f: int f,
    v: Count64
):<!wrt> void = "mac#anth_k_wstat_store"
(* A worker's chunk bytes, written only as half an L2 share (setup_worker) and read back as such
   (tools/lint/tcb.toml, c_cells_hold_their_writes). *)
extern fun k_chunk{w:nat | w < POOL_MAX}(
    w: int w
):<!ref> natLte(CHUNK_SHARE_MAX) = "mac#anth_k_chunk"
extern fun k_set_chunk{w:nat | w < POOL_MAX}(
    w: int w,
    v: natLte(CHUNK_SHARE_MAX)
):<!wrt> void = "mac#anth_k_set_chunk"
extern fun k_hw_fd{w,i:nat | w < POOL_MAX; i < 3}(
    w: int w,
    i: int i
):<!ref> int = "mac#anth_k_hw_fd"
extern fun k_set_hw_fd{w,i:nat | w < POOL_MAX; i < 3}(
    w: int w,
    i: int i,
    v: int
):<!wrt> void = "mac#anth_k_set_hw_fd"
extern fun k_context{w:nat | w < POOL_MAX}(w: int w):<!ref> ptr = "mac#anth_k_context"
extern fun k_set_context{w:nat | w < POOL_MAX}(
    w: int w,
    c: ptr
):<!wrt> void = "mac#anth_k_set_context"
(* The worker's CPU time at the last sample, written only as Count64 (judge_workers). *)
extern fun k_cpu_ns_seen{w:nat | w < POOL_MAX}(w: int w):<!ref> Count64 = "mac#anth_k_cpu_ns_seen"
extern fun k_set_cpu_ns_seen{w:nat | w < POOL_MAX}(
    w: int w,
    v: Count64
):<!wrt> void = "mac#anth_k_set_cpu_ns_seen"
extern fun k_active{w:nat | w < POOL_MAX}(w: int w):<!ref> int = "mac#anth_k_active"
extern fun k_set_active{w:nat | w < POOL_MAX}(
    w: int w,
    v: int
):<!wrt> void = "mac#anth_k_set_active"
extern fun k_pool_lock():<!wrt>(PoolStartHeld | void) = "mac#anth_k_pool_lock"
extern fun k_pool_unlock(pf: PoolStartHeld | (*none*) ):<!wrt> void = "mac#anth_k_pool_unlock"
extern fun k_pool_started(pf: !PoolStartHeld | (*none*) ):<!ref> int = "mac#anth_k_pool_started"
extern fun k_pool_set_started(
    pf: !PoolStartHeld | v: int
):<!wrt> void = "mac#anth_k_pool_set_started"
extern fun k_visual_next_build():<!wrt> int = "mac#anth_k_visual_next_build"
(* The registers, one pair of bindings per class (see REG_IS_FLAG). *)
extern fun k_reg_flag{i:int | REG_IS_FLAG(i)}(i: int i):<!ref> RegFlag = "mac#anth_k_reg"
extern fun k_set_reg_flag{i:int | REG_IS_FLAG(i)}(
    i: int i,
    v: RegFlag
):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_pool{i:int | REG_IS_POOL(i)}(i: int i):<!ref> RegPool = "mac#anth_k_reg"
extern fun k_set_reg_pool{i:int | REG_IS_POOL(i)}(
    i: int i,
    v: RegPool
):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_chunks{i:int | REG_IS_CHUNKS(i)}(i: int i):<!ref> RegChunks = "mac#anth_k_reg"
extern fun k_set_reg_chunks{i:int | REG_IS_CHUNKS(i)}(
    i: int i,
    v: RegChunks
):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_line{i:int | REG_IS_LINE(i)}(i: int i):<!ref> RegLine = "mac#anth_k_reg"
extern fun k_set_reg_line{i:int | REG_IS_LINE(i)}(
    i: int i,
    v: RegLine
):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_tally{i:int | REG_IS_TALLY(i)}(i: int i):<!ref> RegTally = "mac#anth_k_reg"
extern fun k_set_reg_tally{i:int | REG_IS_TALLY(i)}(
    i: int i,
    v: RegTally
):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_build(i: int REG_WRAP_BUILD):<!ref> RegBuild = "mac#anth_k_reg"
extern fun k_set_reg_build(i: int REG_WRAP_BUILD, v: RegBuild):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_forced(i: int REG_FORCED):<!ref> RegForced = "mac#anth_k_reg"
extern fun k_set_reg_forced(i: int REG_FORCED, v: RegForced):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_sampled(i: int REG_LOAD_SAMPLED_AT):<!ref> Instant = "mac#anth_k_reg"
extern fun k_set_reg_sampled(
    i: int REG_LOAD_SAMPLED_AT,
    v: Instant
):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_wrap_document():<!ref> ptr = "mac#anth_k_wrap_document"
extern fun k_set_wrap_document(p: ptr):<!wrt> void = "mac#anth_k_set_wrap_document"
(* The first file of each chunk: parsed where it is read (search_first). *)
extern fun k_search_first{i:nat | i <= SEARCH_CHUNKS}(
    i: int i
):<!ref> int = "mac#anth_k_search_first"
extern fun k_set_search_first{i:nat | i <= SEARCH_CHUNKS}(
    i: int i,
    v: Sz
):<!wrt> void = "mac#anth_k_set_search_first"
extern fun k_parked{i:nat | i < SEARCH_CHUNKS}(i: int i):<!ref> ptr = "mac#anth_k_parked"
extern fun k_set_parked{i:nat | i < SEARCH_CHUNKS}(
    i: int i,
    p: ptr
):<!wrt> void = "mac#anth_k_set_parked"
(* The timer of a worker's thread, written only as one (worker_start). *)
extern fun k_timer{w:nat | w < POOL_MAX}(w: int w):<!ref> ThreadTimer = "mac#anth_k_timer"
extern fun k_set_timer{w:nat | w < POOL_MAX}(
    w: int w,
    v: ThreadTimer
):<!wrt> void = "mac#anth_k_set_timer"
(* A worker's number in the place of a pointer, as a thread is handed its word: any 64-bit value comes back
   as it went in. *)
extern fun k_word_ptr(v: llint):<> ptr = "mac#anth_k_word_ptr"
extern fun k_ptr_word(p: ptr):<> I64 = "mac#anth_k_ptr_word"
extern fun k_hw_open(config: HwConfig):<!wrt> int = "mac#anth_k_hw_open"
extern fun k_hw_enable(fd: int):<!wrt> void = "mac#anth_k_hw_enable"
extern fun k_hw_disable(fd: int):<!wrt> void = "mac#anth_k_hw_disable"
extern fun k_hw_read(fd: int):<!ref> I64 = "mac#anth_k_hw_read"
(* The box's own WorkerJob(k) tag selects the work (worker_jobs.dats). *)
extern fun k_run_job(context: ptr, job: ptr):<1> ptr = "mac#anth_k_run_job"
extern fun k_context_open():<1> ptr = "mac#anth_k_context_open"

(* ---- small helpers ---- *)
fn uint_of(i: Nat):<> uint = g0int2uint_int_uint(i)

(* An indexed int as an llint, the same value. *)
fn llint_of{v:int}(v: int(v)):<> llint(v) = g1int2int_int_llint(v)

(* A ring counter word as the int below m it is, else 0. *)
fn counter_below{m:pos}(x: uint, m: int m):<> natLt(m) = let
    val x = int_of_llint(llint_of_any_int(g0uint2int_uint_int(x)))
in
    if x < 0 then 0 else if x < m then x else 0
end

fn ring_index(x: uint):<> natLt(RING_SLOTS) =
    counter_below(g0uint_land_uint(x, uint_of(RING_SLOTS - 1)), RING_SLOTS)

(* The ring a kind's results return on, the one after the job ring and the kinds before it. *)
fn result_ring{k:nat | k < 2}(kind: int(k)):<> int(RING_JOBS + 1 + k) = kind + 1

(* An entry taken from a ring: whether there was one, its kind and its payload. *)
typedef RingEntry = @(bool, WorkerKind, ptr)

fn no_entry():<> RingEntry = @(false, 0, the_null_ptr)

(* A line register and a tally register as the ints they hold. *)
fn reg_line{i:int | REG_IS_LINE(i)}(i: int i):<!ref> Sz = int_of_llint(k_reg_line(i))

fn set_reg_line{i:int | REG_IS_LINE(i)}(i: int i, line: Sz):<!wrt> void =
    k_set_reg_line(i, llint_of(line))

fn reg_tally{i:int | REG_IS_TALLY(i)}(i: int i):<!ref> natLte(I32_MAX) =
    int_of_llint(k_reg_tally(i))

(* A chunk count register as the int it holds. *)
fn reg_chunks{i:int | REG_IS_CHUNKS(i)}(i: int i):<!ref> natLte(SEARCH_CHUNKS) =
    int_of_llint(k_reg_chunks(i))

fn set_reg_chunks{i:int | REG_IS_CHUNKS(i)}(i: int i, n: natLte(SEARCH_CHUNKS)):<!wrt> void =
    k_set_reg_chunks(i, llint_of(n))

(* Which way a counting register moves. *)
datatype RegStep =
    | RegUp of ()
    | RegDown of ()

(* One step of a tally register, held at 0 and at the end of the int range (clamp: a job is taken
   only after it was sent, so a count of jobs in flight does not pass 0, and neither it nor the
   searches begun reach 2^31). *)
fn reg_bump{i:int | REG_IS_TALLY(i)}(i: int i, step: RegStep):<!ref,!wrt> void = let
    val v = k_reg_tally(i)
in
    case+ step of
    | RegUp() =>
        if v < 2147483647LL then
            k_set_reg_tally(i, v + 1LL)
        else
            ()
    | RegDown() =>
        if v > 0LL then
            k_set_reg_tally(i, v - 1LL)
        else
            ()
end

fn reg_flag{i:int | REG_IS_FLAG(i)}(i: int i):<!ref> bool = k_reg_flag(i) <> 0LL

fn reg_pool{i:int | REG_IS_POOL(i)}(i: int i):<!ref> natLte(POOL_MAX) = int_of_llint(k_reg_pool(i))

fn set_reg_pool{i:int | REG_IS_POOL(i)}(i: int i, n: natLte(POOL_MAX)):<!wrt> void =
    k_set_reg_pool(i, llint_of(n))

fn pool_count():<!ref> natLte(POOL_MAX) = reg_pool(REG_COUNT)

fn pool_slots():<!ref> natLte(POOL_MAX) = reg_pool(REG_SLOTS)

(* Unboxed results: ~1 is "none", any other value is in range. *)
typedef maybe_wid = [i:int | i >= ~1; i < POOL_MAX] int i
typedef maybe_chunk = [i:int | i >= ~1; i < SEARCH_CHUNKS] int i

(* A worker the main thread may address: one of the started ones. *)
fn started_worker(w: wid):<!ref> maybe_wid = if w < pool_count() then w else ~1

fn wstat_add{f:nat | f < WSTATS}(w: wid, f: int f, v: Count64):<!ref,!wrt> void =
    k_wstat_store(w, f, count64_add(k_wstat(w, f), v))

(* ---- rings ---- *)
fn ring_empty{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r
):<!ref> bool = k_head(pf | w, r) = k_tail(pf | w, r)

(* How many entries wait in the ring (clamp: an entry is put only where there is room, so tail - head
   is at most RING_SLOTS). *)
fn ring_depth{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r
):<!ref> natLte(RING_SLOTS) =
    counter_below(g0uint_sub_uint(k_tail(pf | w, r), k_head(pf | w, r)), RING_SLOTS + 1)

fn ring_room{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r
):<!ref> bool = g0uint_sub_uint(k_tail(pf | w, r), k_head(pf | w, r)) < uint_of(RING_SLOTS)

(* Puts an entry behind the last one; the ring has room. *)
fn ring_put{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r,
    kind: WorkerKind,
    payload: ptr
):<!ref,!wrt> void = let
    val tail = k_tail(pf | w, r)
    val s = ring_index(tail)
    val () = k_set_slot_kind(pf | w, r, s, kind)
    val () = k_set_slot_payload(pf | w, r, s, payload)
in
    k_set_tail(pf | w, r, g0uint_add_uint(tail, uint_of(1)))
end

(* Takes the oldest entry; the ring is not empty. *)
fn ring_first{w,r:nat | w < POOL_MAX; r < RINGS}(
    pf: !RingHeld(w, r) | w: int w,
    r: int r
):<!ref,!wrt> RingEntry = let
    val head = k_head(pf | w, r)
    val s = ring_index(head)
    (* WORKER_JOB_SEARCH, or else a wrap job *)
    val kind = (
        if k_slot_kind(pf | w, r, s) = WORKER_JOB_SEARCH then
            WORKER_JOB_SEARCH
        else
            WORKER_JOB_WRAP
    ): WorkerKind
    val payload = k_slot_payload(pf | w, r, s)
    val () = k_set_head(pf | w, r, g0uint_add_uint(head, uint_of(1)))
in
    @(true, kind, payload)
end

(* Whether the entry was put: false when the ring is full. *)
fn ring_push{r:nat | r < RINGS}(
    w: wid,
    r: int r,
    kind: WorkerKind,
    payload: ptr
):<!ref,!wrt> bool = let
    val (pf | ()) = k_ring_lock(w, r)
    val room = ring_room(pf | w, r)
    val () =
        if room then
            ring_put(pf | w, r, kind, payload)
        else
            ()
    val () = k_ring_unlock(pf | w, r)
in
    room
end

(* The oldest entry of the ring, taken out of it; the owner and the thieves of a job ring take turns
   under its lock. *)
fn ring_take{r:nat | r < RINGS}(w: wid, r: int r):<!ref,!wrt> RingEntry = let
    val (pf | ()) = k_ring_lock(w, r)
    val entry = (
        if ring_empty(pf | w, r) then
            no_entry()
        else
            ring_first(pf | w, r)
    ): RingEntry
    val () = k_ring_unlock(pf | w, r)
in
    entry
end

(* ---- worker side ---- *)
fun steal_from{k,n:nat | k <= n; n <= POOL_MAX} .<n-k>. (
    w: wid,
    k: int k,
    n: int n
):<!ref,!wrt> RingEntry =
    if k < n then let
        val c = ring_take((w + k) % n, RING_JOBS)
    in
        if c.0 then c else steal_from(w, k + 1, n)
    end else
        no_entry()

(* Whose ring a claimed job came from. *)
datatype ClaimedFrom =
    | FromOwnRing of ()
    | FromOtherRing of ()

(* (claimed, kind, payload, ring) *)
fn claim_any(w: wid):<!ref,!wrt> @(bool, WorkerKind, ptr, ClaimedFrom) = let
    val own = ring_take(w, RING_JOBS)
in
    if own.0 then
        @(true, own.1, own.2, FromOwnRing())
    else let
        val n = pool_slots()
    in
        if n >= 1 then let
            val c = steal_from(w, 1, n)
        in
            @(c.0, c.1, c.2, FromOtherRing())
        end else
            @(false, 0, the_null_ptr, FromOtherRing())
    end
end

(* Whether the hardware counters of a worker run. *)
datatype CounterSwitch =
    | CountersOn of ()
    | CountersOff of ()

fun hw_each{i:nat | i <= 3} .<3-i>. (w: wid, i: int i, sw: CounterSwitch):<!ref,!wrt> void =
    if i < 3 then let
        val fd = k_hw_fd(w, i)
        val () =
            if fd >= 0 then (
                case+ sw of
                | CountersOn() => k_hw_enable(fd)
                | CountersOff() => k_hw_disable(fd)
            ) else
                ()
    in
        hw_each(w, i + 1, sw)
    end else
        ()

fun hw_publish{i:nat | i <= 3} .<3-i>. (w: wid, i: int i):<!ref,!wrt> void =
    if i < 3 then let
        val fd = k_hw_fd(w, i)
        val () =
            if fd >= 0 then
                k_wstat_store(w, STAT_HW + i, count64_of(k_hw_read(fd)))
            else
                ()
    in
        hw_publish(w, i + 1)
    end else
        ()

fn hw_config(i: natLt(3)):<> HwConfig =
    if i = 0 then
        HW_CYCLES
    else if i = 1 then
        HW_INSTRUCTIONS
    else
        HW_CACHE_MISSES

fun hw_open{i:nat | i <= 3} .<3-i>. (w: wid, i: int i, sw: CounterSwitch):<!wrt> void =
    if i < 3 then let
        val () = k_set_hw_fd(
            w,
            i,
            case+ sw of
            | CountersOn() => k_hw_open(hw_config(i))
            | CountersOff() => ~1
        )
    in
        hw_open(w, i + 1, sw)
    end else
        ()

(* ANTHRACITE_THREAD_JITTER=1 (tests): random short delays before jobs so
   completion order varies run to run and ordering bugs cannot hide. *)
fn jitter(w: wid):<!ref,!wrt> void =
    if not(reg_flag(REG_JITTER)) then
        ()
    else let
        val x = (kernel_clock_now() % 1000003LL) + llint_of(w * 7919)
        val y = ((x * 1103515245LL + 12345LL) % 2147483647LL)
        val pick = (y % 3LL)
    in
        if pick = 0LL then
            thread_yield()
        else if pick = 1LL then let
            (* a delay that was cut short is a random one as well *)
            val _ = thread_pause(int_of_llint(y % 400LL))
        in
        end else
            ()
    end

(* The main thread drains results every frame; a full ring only waits. *)
fun push_result{r:nat | r < RINGS}(
    w: wid,
    r: int r,
    kind: WorkerKind,
    result: ptr
):<!ntm,!ref,!wrt> void =
    if ring_push(w, r, kind, result) then
        ()
    else let
        val () = thread_yield()
    in
        push_result(w, r, kind, result)
    end

fn run_one(w: wid, kind: WorkerKind, payload: ptr, from: ClaimedFrom):<1> void = let
    val () = jitter(w)
    val t0 = kernel_clock_now()
    val () = hw_each(w, 0, CountersOn())
    val result = k_run_job(k_context(w), payload)
    val () = hw_each(w, 0, CountersOff())
    val () = hw_publish(w, 0)
    val () = push_result(w, result_ring(kind), kind, result)
    val () = wstat_add(w, STAT_BUSY_NS, count64_of(kernel_clock_now() - t0))
    val () = wstat_add(w, STAT_JOBS, 1LL)
in
    case+ from of
    | FromOtherRing() => wstat_add(w, STAT_STEALS, 1LL)
    | FromOwnRing() => ()
end

(* Sleeps while the worker's own job ring is empty. No wake is lost: the ring is looked at under its
   lock, and the wait lets go of that lock and starts to sleep in one step. A job put before the look
   is seen by it; one put after it finds the worker asleep already, so the signal that follows the
   job (workers_submit) wakes it. The wait may also end on its own: worker_loop then finds no job and
   comes back here, where the ring is looked at again. *)
fn sleep_once(w: wid):<!ref,!wrt> void = let
    val (pf | ()) = k_ring_lock(w, RING_JOBS)
    val () =
        if ring_empty(pf | w, RING_JOBS) then let
            val () = wstat_add(w, STAT_SLEEPS, 1LL)
        in
            k_ring_wait(pf | w)
        end else
            ()
in
    k_ring_unlock(pf | w, RING_JOBS)
end

fun worker_loop(w: wid):<1> void = let
    val c = claim_any(w)
in
    if c.0 then let
        val () = run_one(w, c.1, c.2, c.3)
    in
        worker_loop(w)
    end else let
        val () = sleep_once(w)
    in
        worker_loop(w)
    end
end

fn worker_run(w: wid):<1> void = let
    val () = machine_pin_self(w)
    val () = hw_open(
        w,
        0,
        if reg_flag(REG_COUNTERS) then
            CountersOn()
        else
            CountersOff()
    )
    val () = k_set_context(w, k_context_open())
in
    worker_loop(w)
end

(* The worker a thread's start argument names, ~1 for none. *)
fn start_worker(arg: ptr):<> maybe_wid = let
    val w = k_ptr_word(arg)
in
    if w < 0LL then
        ~1
    else if w < 32LL then
        int_of_llint(w)
    else
        ~1
end

(* The start argument is checked once: outside [0, POOL_MAX) the thread ends at once, touching no
   lock, ring or counter. *)
implement worker_main(arg) = let
    val w = start_worker(arg)
    val () = if w >= 0 then worker_run(w) else ()
in
    the_null_ptr
end

fn quota_log(answer: QuotaAnswer):<1> void =
    case+ answer of
    | QuotaRead() => ()
    | QuotaMalformed() =>
        println!("event=cgroup_quota status=rejected reason=malformed fallback=no_limit")

fun setup_worker{i,n:nat | i <= n; n <= POOL_MAX} .<n-i>. (i: int i, wanted: int n):<1> void =
    if i < wanted then let
        val () = k_set_chunk(i, quotient(machine_cache_share(i), 2))
        val () = k_set_context(i, the_null_ptr)
    in
        setup_worker(i + 1, wanted)
    end else
        ()

(* Starts the thread of worker w and keeps its timer. *)
fn worker_start(w: wid):<!wrt> [b:bool] ThreadAnswer(b) = let
    var timer: ThreadTimer?
    val answer = thread_start(worker_main, k_word_ptr(llint_of(w)), timer)
    val () =
        case+ answer of
        | ThreadStarted() => let
                prval () = opt_unsome(timer)
                val () = k_set_timer(w, timer)
                prval () = topize(timer)
            in
            end
        | ThreadRefused() => let
                prval () = opt_unnone(timer)
            in
            end
in
    answer
end

(* The workers from i on, up to the first the system refuses: how many run then. *)
fun start_workers{i,n:nat | i <= n; n <= POOL_MAX} .<n-i>. (
    i: int i,
    wanted: int n
):<!wrt> natLte(n) =
    if i >= wanted then
        i
    else
        case+ worker_start(i) of
        | ThreadStarted() => start_workers(i + 1, wanted)
        | ThreadRefused() => i

(* The cores the cgroup quota leaves: the main thread takes one of its CPUs. *)
fn quota_cores{q:int}(cores: natLte(POOL_MAX), quota: int q):<> natLte(POOL_MAX) =
    if quota > 0 then (
        if cores > quota - 1 then
            (if quota - 1 > 0 then quota - 1 else 0)
        else
            cores
    ) else
        cores

(* The forced count (config size + 1; 0: automatic), else one worker per core, at most
   AUTO_WORKERS_MAX. *)
fn wanted_workers{f:nat | f <= POOL_MAX + 1}(
    n: natLte(POOL_MAX),
    forced: int f
):<> natLte(POOL_MAX) =
    if forced > 0 then
        forced - 1
    else if n > AUTO_WORKERS_MAX then
        AUTO_WORKERS_MAX
    else
        n

(* Starts the workers, under the lock of the pool's start; the answer is for quota_log. *)
fn pool_start(lock: !PoolStartHeld | (*none*) ):<1> QuotaAnswer = let
    val survey = machine_survey()
    val () = set_reg_pool(REG_HOST_CORES, survey.cores)
    val n = quota_cores(survey.cores, survey.allowed)
    val wanted = wanted_workers(n, int_of_llint(k_reg_forced(REG_FORCED)))
    val () =
        if wanted < 1 then
            ()
        else let
            val () = set_reg_pool(REG_SLOTS, wanted)
        in
            setup_worker(0, wanted)
        end
    val () =
        if wanted < 1 then
            ()
        else let
            (* The main thread is claimed before any worker can ask. *)
            val _ = thread_is_main()
        in
            set_reg_pool(REG_COUNT, start_workers(0, wanted))
        end
    val () = k_pool_set_started(lock | 1)
in
    survey.quota
end

(* The forced pool size the shell asked for as REG_FORCED holds it: size + 1 (0 is automatic). *)
fn forced_of(size: natLte(POOL_MAX)):<> RegForced = llint_of(size + 1)

(* The configuration from the shell. The registers before REG_COUNT are written only while no worker
   exists (the pool is not started); the main thread's wrap/search switches any time. *)
implement workers_configure(config) = let
    val (pf | ()) = k_pool_lock()
    val started = k_pool_started(pf | ) <> 0
    val () =
        if started then
            ()
        else let
            val () = k_set_reg_forced(
                REG_FORCED,
                if config.size_auto then
                    0LL
                else
                    forced_of(config.size)
            )
            val () = k_set_reg_flag(REG_JITTER, if config.jitter then 1LL else 0LL)
        in
            k_set_reg_flag(REG_COUNTERS, if config.counters then 1LL else 0LL)
        end
    val () = k_pool_unlock(pf | )
    val () =
        if started then
            println!(
                "event=workers_configure status=rejected reason=pool_started fallback=running_pool"
            )
        else
            ()
    val () = k_set_reg_flag(REG_WRAP_OFF, if config.wrap then 0LL else 1LL)
in
    k_set_reg_flag(REG_SEARCH_OFF, if config.search then 0LL else 1LL)
end

implement workers_set_wrap(on) =
    k_set_reg_flag(
        REG_WRAP_OFF,
        case+ on of
        | On() => 0LL
        | Off() => 1LL
    )

implement workers_set_search(on) =
    k_set_reg_flag(
        REG_SEARCH_OFF,
        case+ on of
        | On() => 0LL
        | Off() => 1LL
    )

implement workers_set_search_limit(limit) = k_set_reg_tally(REG_SEARCH_LIMIT, llint_of(limit))

implement search_worker_limit() = reg_tally(REG_SEARCH_LIMIT)

implement workers_host_cores() = reg_pool(REG_HOST_CORES)

(* The size the C test driver passed: a negative one is the automatic size (size_auto), counted 0. *)
implement workers_configure_flat(size, jitter, counters, wrap, search) = let
    val size = int_of_llint(llint_of_any_int(size))
in
    if size > POOL_MAX then
        false
    else let
        val () = workers_configure(@{
            size_auto = size < 0,
            size = (if size < 0 then 0 else size): natLte(POOL_MAX),
            jitter = jitter <> 0,
            counters = counters <> 0,
            wrap = wrap <> 0,
            search = search <> 0
        })
    in
        true
    end
end

(* Starts the pool on the first call. The starter holds the lock until the workers run, so a thread
   that comes meanwhile waits for it there and then sees what it wrote (REG_COUNT and the rest). A
   worker needs no lock for the registers it reads: they are written before its pthread_create. *)
implement workers_ensure() = let
    val (pf | ()) = k_pool_lock()
    val answer = (
        if k_pool_started(pf | ) <> 0 then
            QuotaRead()
        else
            pool_start(pf | )
    ): QuotaAnswer
    val () = k_pool_unlock(pf | )
    val () = quota_log(answer)
in
    pool_count()
end

implement workers_count() = pool_count()

(* Whether the machine told its load twice, so the time between the two readings can be judged. *)
datatype LoadSample =
    | LoadMeasured of ()
    | LoadUnmeasured of ()

(* How busy worker i's core was between the two readings, and how long that is. *)
fn core_load(i: wid, sample: LoadSample):<1> @(LoadNs, LoadNs) =
    case+ sample of
    | LoadMeasured() => machine_core_load(i)
    | LoadUnmeasured() => @(0LL, 0LL)

(* A core is free for us when other programs used less than half of it since
   the last sample; our own worker's time on that core does not count. *)
fun judge_workers{i:nat | i <= POOL_MAX}{a:nat | a <= i} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    sample: LoadSample,
    active: int a
):<1> natLte(POOL_MAX) =
    if i < n then let
        (* A worker's CPU time is held at COUNT64_MAX (clamp: count64_of, 208 days of it). *)
        val mine = count64_of(thread_time(k_timer(i)))
        val @(busy, span) = core_load(i, sample)
        val foreign = busy - (mine - k_cpu_ns_seen(i))
        val free = span <= 0LL orelse foreign * 2LL < span
        val () = k_set_active(i, if free then 1 else 0)
        val () = k_set_cpu_ns_seen(i, mine)
    in
        if free then
            judge_workers(i + 1, n, sample, active + 1)
        else
            judge_workers(i + 1, n, sample, active)
    end else
        active

fn refresh_load():<1> void = let
    val now = kernel_clock_now()
    val sampled = k_reg_sampled(REG_LOAD_SAMPLED_AT)
in
    if sampled <> 0LL andalso now - sampled < LOAD_SAMPLE_NS then
        ()
    else let
        val ok = machine_load_read()
        val n = pool_count()
        val sample = (
            if ok andalso sampled <> 0LL then
                LoadMeasured()
            else
                LoadUnmeasured()
        ): LoadSample
        val active = judge_workers(0, n, sample, 0)
        val active: natLte(POOL_MAX) =
            if active = 0 andalso n > 0 then let
                val () = k_set_active(0, 1)
            in
                1
            end else
                active
        val () = set_reg_pool(REG_ACTIVE_COUNT, active)
        val () = machine_load_keep()
    in
        k_set_reg_sampled(REG_LOAD_SAMPLED_AT, now)
    end
end

implement workers_active() =
    if workers_ensure() = 0 then
        0
    else let
        val () = refresh_load()
    in
        reg_pool(REG_ACTIVE_COUNT)
    end

implement workers_is_active(worker) = let
    val w = started_worker(worker)
in
    if w >= 0 then let
        val () = refresh_load()
    in
        k_active(w) <> 0
    end else
        false
end

(* The smaller of best and a worker's chunk that is set (above 0). *)
fn chunk_min{b:int | 1 <= b}(
    c: natLte(CHUNK_SHARE_MAX),
    best: int(b)
):<> [m:int | 1 <= m; m <= b] int(m) =
    if c < 1 then
        best
    else if c < best then
        c
    else
        best

fun min_chunk{i:nat | i <= POOL_MAX}{b:int | 1 <= b; b <= DEFAULT_L2_BYTES / 2} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    best: int(b)
):<!ref> [c:int | 1 <= c; c <= DEFAULT_L2_BYTES / 2] int(c) =
    if i < n then let
        val c = k_chunk(i)
    in
        min_chunk(i + 1, n, chunk_min(c, best))
    end else
        best

implement workers_chunk_bytes() = min_chunk(0, pool_count(), DEFAULT_L2_BYTES / 2)

(* ---- main-thread submit / take ---- *)
implement workers_has_room(worker) = let
    val w = started_worker(worker)
in
    if w < 0 then
        false
    else let
        val (pf | ()) = k_ring_lock(w, RING_JOBS)
        val room = ring_room(pf | w, RING_JOBS)
        val () = k_ring_unlock(pf | w, RING_JOBS)
    in
        room
    end
end

implement workers_queued(worker) = let
    val w = started_worker(worker)
in
    if w < 0 then
        0
    else let
        val (pf | ()) = k_ring_lock(w, RING_JOBS)
        val depth = ring_depth(pf | w, RING_JOBS)
        val () = k_ring_unlock(pf | w, RING_JOBS)
    in
        depth
    end
end

(* The signal comes after the job is in the ring and its lock released (sleep_once says why that
   wake cannot be lost). *)
implement workers_submit(worker, kind, job, sent) = let
    val w = started_worker(worker)
in
    if w < 0 then
        job
    else if ring_push(w, RING_JOBS, kind, job) then let
        val () = k_ring_wake(w)
    in
        sent
    end else
        job
end

implement workers_has_result(worker, kind) = let
    val w = started_worker(worker)
in
    if w < 0 then
        false
    else let
        val r = result_ring(kind)
        val (pf | ()) = k_ring_lock(w, r)
        val empty = ring_empty(pf | w, r)
        val () = k_ring_unlock(pf | w, r)
    in
        not(empty)
    end
end

implement workers_take(worker, kind, none) = let
    val w = started_worker(worker)
in
    if w < 0 then
        none
    else let
        val entry = ring_take(w, result_ring(kind))
    in
        if entry.0 then entry.2 else none
    end
end

(* Sums over the pool, for tests and benchmarks. *)
fn total_field(field: WorkerTotal):<> natLt(WSTATS) =
    if field = WORKER_TOTAL_JOBS then
        STAT_JOBS
    else if field = WORKER_TOTAL_STEALS then
        STAT_STEALS
    else if field = WORKER_TOTAL_BUSY_NS then
        STAT_BUSY_NS
    else if field = WORKER_TOTAL_CYCLES then
        STAT_HW
    else if field = WORKER_TOTAL_INSTRUCTIONS then
        STAT_HW + 1
    else
        STAT_HW + 2

(* The sum of field f over workers i.. n: each word is a Count64, so after i words the sum is at
   most i * COUNT64_MAX, and for POOL_MAX words it still fits 64 bits. *)
fun sum_field
    {i:nat | i <= POOL_MAX}
    {f:nat | f < WSTATS}
    {a:nat | a <= i * COUNT64_MAX}
    .<POOL_MAX-i>.
(i: int i, n: natLte(POOL_MAX), f: int f, acc: llint(a)):<!ref> I64 =
    if i < n then
        sum_field(i + 1, n, f, acc + k_wstat(i, f))
    else
        acc

implement workers_total(field) = sum_field(0, pool_count(), total_field(field), 0LL)

(* The C counter goes round through the negative ints after 2^31 builds: those read 2^31 higher, so
   the numbers go round 0 .. 2^31 - 1. *)
implement visual_next_build() = let
    val v = int_of_llint(llint_of_any_int(k_visual_next_build()))
in
    if v >= 0 then v else v + 2147483647 + 1
end

(* ---- main-thread dispatch record for background line shaping ---- *)
implement wrap_plan(document, build, start) = let
    val build = llint_of_any_int(build)
    val fresh = not(k_wrap_document() = document) orelse k_reg_build(REG_WRAP_BUILD) <> build
    val () =
        if fresh then let
            val () = k_set_wrap_document(document)
            val () = k_set_reg_build(REG_WRAP_BUILD, build)
            val () = set_reg_line(REG_WRAP_START, start)
        in
            set_reg_line(REG_WRAP_CURSOR, 0)
        end else
            ()
in
    reg_line(REG_WRAP_CURSOR)
end

implement wrap_set_cursor(cursor) = set_reg_line(REG_WRAP_CURSOR, cursor)

implement wrap_start() = reg_line(REG_WRAP_START)

fun pick{i:nat | i <= POOL_MAX}{b:int | b >= ~1; b < POOL_MAX} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    cap: RingDepth,
    best: int b,
    depth: natLte(RING_SLOTS)
):<1> [r:int | r >= ~1; r < POOL_MAX] int(r) =
    if i < n then (
        if not(workers_is_active(i) andalso workers_has_room(i)) then
            pick(i + 1, n, cap, best, depth)
        else let
            val q = workers_queued(i)
        in
            if q < cap andalso (best < 0 orelse q < depth) then
                pick(i + 1, n, cap, i, q)
            else
                pick(i + 1, n, cap, best, depth)
        end
    ) else
        best

implement wrap_pick_worker(cap) = pick(0, pool_count(), cap, ~1, 0)

implement workers_pick(cap) = wrap_pick_worker(cap)

implement wrap_sent(worker) = reg_bump(REG_WRAP_TOTAL, RegUp())

implement wrap_received(worker) = reg_bump(REG_WRAP_TOTAL, RegDown())

implement wrap_outstanding() = reg_tally(REG_WRAP_TOTAL)

implement wrap_disable() = k_set_reg_flag(REG_WRAP_DISABLED, 1LL)

implement wrap_enabled() =
    not(reg_flag(REG_WRAP_DISABLED))
        andalso not(reg_flag(REG_WRAP_OFF))
        andalso workers_ensure() > 0

(* ---- main-thread plan for parallel literal search ----
   One search runs at a time. Its files are split into chunks (first file of
   each chunk); finished chunk results that arrive ahead of their turn are
   parked until every earlier chunk has been merged. *)
fn search_chunk_count():<!ref> natLte(SEARCH_CHUNKS) = reg_chunks(REG_SEARCH_CHUNKS)

(* A chunk the running search planned. *)
fn planned_chunk(chunk: SearchChunk):<!ref> maybe_chunk =
    if chunk < search_chunk_count() then chunk else ~1

fun clear_parked{i:nat | i <= SEARCH_CHUNKS} .<SEARCH_CHUNKS-i>. (i: int i):<!wrt> void =
    if i < SEARCH_CHUNKS then let
        val () = k_set_parked(i, the_null_ptr)
    in
        clear_parked(i + 1)
    end else
        ()

(* The chunks a search may plan: the caller's capacity held to 1..SEARCH_CHUNKS. *)
fn search_capacity(capacity: Sz):<> natLte(SEARCH_CHUNKS) =
    if capacity < 1 then
        1
    else if capacity > SEARCH_CHUNKS then
        SEARCH_CHUNKS
    else
        capacity

implement search_begin(capacity) = let
    val () = reg_bump(REG_SEARCH_GENERATION, RegUp())
    val () = k_set_reg_flag(REG_SEARCH_ACTIVE, 1LL)
    val () = set_reg_chunks(REG_SEARCH_CHUNKS, 0)
    val () = set_reg_chunks(REG_SEARCH_DISPATCHED, 0)
    val () = set_reg_chunks(REG_SEARCH_MERGED, 0)
    val () = set_reg_chunks(REG_SEARCH_CAPACITY, search_capacity(capacity))
    val () = clear_parked(0)
in
    reg_tally(REG_SEARCH_GENERATION)
end

implement search_plan_push(first_file) = let
    val n = search_chunk_count()
in
    if n >= reg_chunks(REG_SEARCH_CAPACITY) then
        ()
    else if n < SEARCH_CHUNKS then let
        val () = k_set_search_first(n, first_file)
    in
        set_reg_chunks(REG_SEARCH_CHUNKS, n + 1)
    end else
        ()
end

implement search_plan_close(files) = k_set_search_first(search_chunk_count(), files)

implement search_generation() = reg_tally(REG_SEARCH_GENERATION)

implement search_active() = reg_flag(REG_SEARCH_ACTIVE)

implement search_finish() = k_set_reg_flag(REG_SEARCH_ACTIVE, 0LL)

implement search_chunks() = search_chunk_count()

implement search_first(chunk) =
    if chunk <= search_chunk_count() then let
        val file = int_of_llint(llint_of_any_int(k_search_first(chunk)))
    in
        if file < 0 then
            ~1
        else if file > SZ_MAX_VALUE then
            ~1
        else
            file
    end else
        0

implement search_dispatched() = reg_chunks(REG_SEARCH_DISPATCHED)

implement search_set_dispatched(n) = set_reg_chunks(REG_SEARCH_DISPATCHED, n)

implement search_merged() = reg_chunks(REG_SEARCH_MERGED)

implement search_set_merged(n) = set_reg_chunks(REG_SEARCH_MERGED, n)

implement search_has_parked(chunk) = let
    val c = planned_chunk(chunk)
in
    if c >= 0 then
        ptr_isnot_null(k_parked(c))
    else
        false
end

implement search_park_raw(chunk, result, parked) = let
    val c = planned_chunk(chunk)
in
    if c < 0 then
        result
    else if ptr_is_null(k_parked(c)) then let
        val () = k_set_parked(c, result)
    in
        parked
    end else
        result
end

implement search_unpark_raw(chunk, none) = let
    val c = planned_chunk(chunk)
in
    if c < 0 then
        none
    else let
        val result = k_parked(c)
    in
        if ptr_is_null(result) then
            none
        else let
            val () = k_set_parked(c, the_null_ptr)
        in
            result
        end
    end
end

implement search_sent() = reg_bump(REG_SEARCH_INFLIGHT, RegUp())

implement search_got() = reg_bump(REG_SEARCH_INFLIGHT, RegDown())

implement search_inflight() = reg_tally(REG_SEARCH_INFLIGHT)

implement search_parallel_enabled() = not(reg_flag(REG_SEARCH_OFF)) andalso workers_ensure() > 0
