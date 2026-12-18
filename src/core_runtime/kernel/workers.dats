(* Worker pool (see core_runtime/workers.sats), pure ATS2 over the root cells,
   atomics and syscalls of kernel.cats. Every worker, ring, slot, CPU, register
   and buffer index reaching a macro is a static natural number below its
   table size; syscall results are checked before use (open/read failures read
   as "no data", never as data). Shared-state budget per job: one slot write
   and one release store of `tail` by the main thread, one CAS on `head` by the
   worker that claims it, one SPSC push of the result, and a futex wake only
   when the worker sleeps. Thieves read other rings only while idle. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). The
   lint (64 bit) counters and clocks keep the prelude operators: their cells are untyped in C. *)
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
#include "foundation/quotient.hats"
staload "flag.sats"
staload "core_runtime/workers.sats"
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
#define CPU_WORDS 16
#define CPU_SETS 8
#define REGS 64
#define SEARCH_CHUNKS 4096
#define MAX_CPUS 1024
#define TEXT_BYTES 262144
#define PATH_BYTES 1024
#define SPIN_ROUNDS 4000
#define LOAD_SAMPLE_NS 250000000L
#define DEFAULT_L2_BYTES 1048576
(* worker statistics words *)
#define STAT_JOBS 0
#define STAT_STEALS 1
#define STAT_BUSY_NS 2
#define STAT_SLEEPS 3
#define STAT_HW 4
(* registers: line 0 is written before any worker starts and read-only after
   (workers read it); the main thread's mutable registers start at line 1. *)
#define REG_SLOTS 0
#define REG_JITTER 1
#define REG_COUNTERS 2
#define REG_FORCED 3
#define REG_COUNT 8
#define REG_LOAD_SAMPLED_AT 9
#define REG_ACTIVE_COUNT 10
#define REG_TICK_NS 11
#define REG_HOST_CORES 12
#define REG_WRAP_BUILD 16
#define REG_WRAP_START 17
#define REG_WRAP_CURSOR 18
#define REG_WRAP_TOTAL 19
#define REG_WRAP_DISABLED 20
#define REG_WRAP_OFF 21
#define REG_SEARCH_OFF 22
#define REG_SEARCH_LIMIT 23
#define REG_SEARCH_GENERATION 24
#define REG_SEARCH_ACTIVE 25
#define REG_SEARCH_CHUNKS 26
#define REG_SEARCH_CAPACITY 27
#define REG_SEARCH_DISPATCHED 28
#define REG_SEARCH_MERGED 29
#define REG_SEARCH_INFLIGHT 30
(* topology scratch sets *)
#define SET_ALLOWED 0
#define SET_SEEN 1
#define SET_MAIN_L3 2
#define SET_SIBLINGS 3
#define SET_TMP 4
(* /proc/stat samples *)
#define SAMPLE_PREV 0
#define SAMPLE_NOW 1
(* perf_event hardware configs: cycles, instructions, cache misses *)
#define HW_CYCLES 0
#define HW_INSTRUCTIONS 1
#define HW_CACHE_MISSES 3
(* A worker's share of its L2 stays below 1 GiB (a chunk is half of it). *)
#define CHUNK_SHARE_MAX 1073741824

typedef wid = natLt(POOL_MAX)
typedef rid = natLt(RINGS)
typedef cpu = natLt(MAX_CPUS)
typedef setid = natLt(CPU_SETS)

(* ---- adaptor macros (kernel.cats) ---- *)
extern fun k_tail_relaxed{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r
): uint = "mac#anth_k_ring_tail_relaxed"
extern fun k_tail_acquire{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r
): uint = "mac#anth_k_ring_tail_acquire"
extern fun k_tail_release{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r,
    v: uint
): void = "mac#anth_k_ring_tail_release"
extern fun k_head_relaxed{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r
): uint = "mac#anth_k_ring_head_relaxed"
extern fun k_head_acquire{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r
): uint = "mac#anth_k_ring_head_acquire"
extern fun k_head_release{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r,
    v: uint
): void = "mac#anth_k_ring_head_release"
extern fun k_head_cas{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r,
    seen: uint,
    next: uint
): bool = "mac#anth_k_ring_head_cas"
extern fun k_head_cache{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r
): uint = "mac#anth_k_ring_head_cache"
extern fun k_set_head_cache{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r,
    v: uint
): void = "mac#anth_k_ring_set_head_cache"
extern fun k_tail_cache{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r
): uint = "mac#anth_k_ring_tail_cache"
extern fun k_set_tail_cache{w,r:nat | w < POOL_MAX; r < RINGS}(
    w: int w,
    r: int r,
    v: uint
): void = "mac#anth_k_ring_set_tail_cache"
extern fun k_slot_kind{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    w: int w,
    r: int r,
    s: int s
): int = "mac#anth_k_ring_kind"
extern fun k_set_slot_kind{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    w: int w,
    r: int r,
    s: int s,
    v: int
): void = "mac#anth_k_ring_set_kind"
extern fun k_slot_payload{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    w: int w,
    r: int r,
    s: int s
): ptr = "mac#anth_k_ring_payload"
extern fun k_set_slot_payload{w,r,s:nat | w < POOL_MAX; r < RINGS; s < RING_SLOTS}(
    w: int w,
    r: int r,
    s: int s,
    p: ptr
): void = "mac#anth_k_ring_set_payload"
extern fun k_wake_bump{w:nat | w < POOL_MAX}(w: int w): void = "mac#anth_k_wake_bump"
extern fun k_wake_load{w:nat | w < POOL_MAX}(w: int w): uint = "mac#anth_k_wake_load"
extern fun k_sleeping_load{w:nat | w < POOL_MAX}(w: int w): uint = "mac#anth_k_sleeping_load"
extern fun k_sleeping_store{w:nat | w < POOL_MAX}(
    w: int w,
    v: uint
): void = "mac#anth_k_sleeping_store"
extern fun k_futex_wait{w:nat | w < POOL_MAX}(w: int w, seen: uint): void = "mac#anth_k_futex_wait"
extern fun k_futex_wake{w:nat | w < POOL_MAX}(w: int w): void = "mac#anth_k_futex_wake"
extern fun k_wstat{w,f:nat | w < POOL_MAX; f < WSTATS}(
    w: int w,
    f: int f
): lint = "mac#anth_k_wstat"
extern fun k_wstat_store{w,f:nat | w < POOL_MAX; f < WSTATS}(
    w: int w,
    f: int f,
    v: lint
): void = "mac#anth_k_wstat_store"
extern fun k_cpu_word{w,i:nat | w < POOL_MAX; i < CPU_WORDS}(
    w: int w,
    i: int i
): ullint = "mac#anth_k_cpu_word"
extern fun k_set_cpu_word{w,i:nat | w < POOL_MAX; i < CPU_WORDS}(
    w: int w,
    i: int i,
    v: ullint
): void = "mac#anth_k_set_cpu_word"
extern fun k_core{w:nat | w < POOL_MAX}(w: int w): int = "mac#anth_k_core"
extern fun k_set_core{w:nat | w < POOL_MAX}(w: int w, v: int): void = "mac#anth_k_set_core"
extern fun k_chunk{w:nat | w < POOL_MAX}(w: int w): int = "mac#anth_k_chunk"
extern fun k_set_chunk{w:nat | w < POOL_MAX}(w: int w, v: int): void = "mac#anth_k_set_chunk"
extern fun k_hw_fd{w,i:nat | w < POOL_MAX; i < 3}(w: int w, i: int i): int = "mac#anth_k_hw_fd"
extern fun k_set_hw_fd{w,i:nat | w < POOL_MAX; i < 3}(
    w: int w,
    i: int i,
    v: int
): void = "mac#anth_k_set_hw_fd"
extern fun k_context{w:nat | w < POOL_MAX}(w: int w): ptr = "mac#anth_k_context"
extern fun k_set_context{w:nat | w < POOL_MAX}(w: int w, c: ptr): void = "mac#anth_k_set_context"
extern fun k_cpu_ns_seen{w:nat | w < POOL_MAX}(w: int w): lint = "mac#anth_k_cpu_ns_seen"
extern fun k_set_cpu_ns_seen{w:nat | w < POOL_MAX}(
    w: int w,
    v: lint
): void = "mac#anth_k_set_cpu_ns_seen"
extern fun k_active{w:nat | w < POOL_MAX}(w: int w): int = "mac#anth_k_active"
extern fun k_set_active{w:nat | w < POOL_MAX}(w: int w, v: int): void = "mac#anth_k_set_active"
extern fun k_pool_state(): int = "mac#anth_k_pool_state"
extern fun k_pool_claim(): bool = "mac#anth_k_pool_claim"
extern fun k_pool_ready(): void = "mac#anth_k_pool_ready"
extern fun k_visual_next_build(): int = "mac#anth_k_visual_next_build"
extern fun k_reg{i:nat | i < REGS}(i: int i): lint = "mac#anth_k_reg"
extern fun k_set_reg{i:nat | i < REGS}(i: int i, v: lint): void = "mac#anth_k_set_reg"
extern fun k_wrap_document(): ptr = "mac#anth_k_wrap_document"
extern fun k_set_wrap_document(p: ptr): void = "mac#anth_k_set_wrap_document"
extern fun k_set_word{s,i:nat | s < CPU_SETS; i < CPU_WORDS}(
    s: int s,
    i: int i
): ullint = "mac#anth_k_set_word"
extern fun k_set_set_word{s,i:nat | s < CPU_SETS; i < CPU_WORDS}(
    s: int s,
    i: int i,
    v: ullint
): void = "mac#anth_k_set_set_word"
extern fun k_cpu_busy{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c
): lint = "mac#anth_k_cpu_busy"
extern fun k_set_cpu_busy{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c,
    v: lint
): void = "mac#anth_k_set_cpu_busy"
extern fun k_cpu_total{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c
): lint = "mac#anth_k_cpu_total"
extern fun k_set_cpu_total{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c,
    v: lint
): void = "mac#anth_k_set_cpu_total"
extern fun k_search_first{i:nat | i <= SEARCH_CHUNKS}(i: int i): int = "mac#anth_k_search_first"
extern fun k_set_search_first{i:nat | i <= SEARCH_CHUNKS}(
    i: int i,
    v: int
): void = "mac#anth_k_set_search_first"
extern fun k_parked{i:nat | i < SEARCH_CHUNKS}(i: int i): ptr = "mac#anth_k_parked"
extern fun k_set_parked{i:nat | i < SEARCH_CHUNKS}(i: int i, p: ptr): void = "mac#anth_k_set_parked"
extern fun k_text{i:nat | i < TEXT_BYTES}(i: int i): int = "mac#anth_k_text"
extern fun k_set_path_byte{i:nat | i < PATH_BYTES}(
    i: int i,
    c: int
): void = "mac#anth_k_set_path_byte"
extern fun k_path_put{o,n:nat | o + n < PATH_BYTES}(
    off: int o,
    s: string n
): void = "mac#anth_k_path_put"
extern fun k_open_path(): int = "mac#anth_k_open_path"
extern fun k_read_text{o,n:nat | o + n <= TEXT_BYTES}(
    fd: int,
    off: int o,
    n: int n
): int = "mac#anth_k_read_text"
extern fun k_close(fd: int): void = "mac#anth_k_close"
extern fun k_getaffinity{s:nat | s < CPU_SETS}(s: int s): int = "mac#anth_k_getaffinity"
extern fun k_getcpu(): int = "mac#anth_k_getcpu"
extern fun k_clk_tck(): lint = "mac#anth_k_clk_tck"
extern fun k_l2_bytes(): lint = "mac#anth_k_l2_bytes"
extern fun k_thread_start{w:nat | w < POOL_MAX}(w: int w): int = "mac#anth_k_thread_start"
extern fun k_thread_clock{w:nat | w < POOL_MAX}(w: int w): void = "mac#anth_k_thread_clock"
extern fun k_thread_cpu_ns{w:nat | w < POOL_MAX}(w: int w): lint = "mac#anth_k_thread_cpu_ns"
extern fun k_pin_self{w:nat | w < POOL_MAX}(w: int w): void = "mac#anth_k_pin_self"
extern fun k_worker_index(arg: ptr): int = "mac#anth_k_worker_index"
extern fun k_yield(): void = "mac#anth_k_yield"
extern fun k_pause(): void = "mac#anth_k_pause"
extern fun k_sleep_us(us: lint): void = "mac#anth_k_sleep_us"
extern fun k_hw_open(config: int): int = "mac#anth_k_hw_open"
extern fun k_hw_enable(fd: int): void = "mac#anth_k_hw_enable"
extern fun k_hw_disable(fd: int): void = "mac#anth_k_hw_disable"
extern fun k_hw_read(fd: int): lint = "mac#anth_k_hw_read"
extern fun k_die(msg: string): void = "mac#anth_k_die"
(* The box's own WorkerJob(k) tag selects the work (worker_jobs.dats). *)
extern fun k_run_job(context: ptr, job: ptr): ptr = "mac#anth_k_run_job"
extern fun k_context_open(): ptr = "mac#anth_k_context_open"
extern fun k_clock_ns(): lint = "mac#anth_k_clock_ns"

(* ---- small helpers ---- *)
(* The one place of this file that stops the process: a call that broke the contract of the
   raw ring API (a worker, kind or chunk that does not exist, a ring without room, a result
   that is not there), a ring that stayed contended past its cap, or a pool size the C test
   driver passed above the limit. The reasons are the log lines. *)
fun contract_halt_die(msg: string): void = k_die(msg)

fun lint_of(i: int): lint = g0int2int_int_lint(i)

fun int_of(x: lint): int = g0int2int_lint_int(x)

fun uint_of(i: int): uint = g0int2uint_int_uint(i)

(* x when 0 <= x < m, else 0. *)
fun below{m:pos}(x: int, m: int m): natLt(m) = let
    val x = airlock_int(x)
in
    if x < 0 then 0 else if x < m then x else 0
end

(* x when 0 <= x < m, else ~1. *)
fun maybe_below{m:nat}(x: int, m: int m): [i:int | i >= ~1; i < m] int(i) = let
    val x = airlock_int(x)
in
    if x < 0 then ~1 else if x < m then x else ~1
end

(* x limited to 0..m. *)
fun clamp_to{m:nat}(x: int, m: int m): natLte(m) = let
    val x = airlock_int(x)
in
    if x < 0 then 0 else if x <= m then x else m
end

fun ring_index(x: uint): natLt(RING_SLOTS) =
    below(g0uint2int_uint_int(g0uint_land_uint(x, uint_of(RING_SLOTS - 1))), RING_SLOTS)

fun ring_room(tail: uint, head: uint): bool = g0uint_sub_uint(tail, head) < uint_of(RING_SLOTS)

fun clamp_wid(i: int): wid = below(i, POOL_MAX)

fun result_ring(kind: int): rid = if kind = WORKER_JOB_SEARCH then 2 else 1

fun reg_int{i:nat | i < REGS}(i: int i): int = int_of(k_reg(i))

fun set_reg_int{i:nat | i < REGS}(i: int i, v: int): void = k_set_reg(i, lint_of(v))

fun reg_bump{i:nat | i < REGS}(i: int i, d: int): void = k_set_reg(i, k_reg(i) + lint_of(d))

fun pool_count(): natLte(POOL_MAX) = clamp_to(reg_int(REG_COUNT), POOL_MAX)

fun pool_slots(): natLte(POOL_MAX) = clamp_to(reg_int(REG_SLOTS), POOL_MAX)

(* Unboxed results: ~1 is "none", any other value is in range. *)
typedef maybe_wid = [i:int | i >= ~1; i < POOL_MAX] int i
typedef maybe_cpu = [i:int | i >= ~1; i < MAX_CPUS] int i
typedef maybe_len = [i:int | i >= ~1; i <= TEXT_BYTES] int i
typedef maybe_chunk = [i:int | i >= ~1; i < SEARCH_CHUNKS] int i

(* A worker index the main thread may address: below the started count. *)
fun started_worker(i: int): maybe_wid = maybe_below(i, pool_count())

fun wstat_add{f:nat | f < WSTATS}(w: wid, f: int f, v: lint): void =
    k_wstat_store(w, f, k_wstat(w, f) + v)

(* ---- rings ---- *)
fun ring_push{r:nat | r < RINGS}(w: wid, r: int r, kind: int, payload: ptr): bool = let
    val tail = k_tail_relaxed(w, r)
    val room =
        ring_room(tail, k_head_cache(w, r))
            orelse let
                val () = k_set_head_cache(w, r, k_head_acquire(w, r))
            in
                ring_room(tail, k_head_cache(w, r))
            end
in
    if room then let
        val s = ring_index(tail)
        val () = k_set_slot_kind(w, r, s, kind)
        val () = k_set_slot_payload(w, r, s, payload)
    in
        let
            val () = k_tail_release(w, r, g0uint_add_uint(tail, uint_of(1)))
        in
            true
        end
    end else
        false
end

(* Claims the oldest job; owner and thieves race only on `head`. The slot is
   read before the CAS: if the CAS wins, nobody can have overwritten it,
   because the producer never reuses a slot until `head` has passed it. *)
(* A failed CAS means another thief took the slot, so every retry follows
   someone's progress. CAS_RETRY_LIMIT is a contention cap, not termination
   fuel and not a proof: the loop is lock-free, its length depends on other
   threads. Reaching the cap is a visible contract_halt_die (a broken ring), never a
   silent result. The decreasing argument only gives the recursion a metric. *)
macdef CAS_RETRY_LIMIT = 268435456

fun job_claim_at{b:nat} .<b>. (budget: Budget(b), v: wid, head: uint): @(bool, int, ptr) =
    case+ budget_check(budget) of
    | BudgetExhausted() => let
            val () = contract_halt_die("job_claim retry limit")
        in
            @(false, 0, the_null_ptr)
        end
    | BudgetLeft() => let
            val tail = k_tail_acquire(v, RING_JOBS)
        in
            if head = tail then
                @(false, 0, the_null_ptr)
            else let
                val s = ring_index(head)
                val kind = k_slot_kind(v, RING_JOBS, s)
                val payload = k_slot_payload(v, RING_JOBS, s)
            in
                if k_head_cas(v, RING_JOBS, head, g0uint_add_uint(head, uint_of(1))) then
                    @(true, kind, payload)
                else
                    job_claim_at(budget_spend(budget), v, k_head_acquire(v, RING_JOBS))
            end
        end

fun job_claim(v: wid): @(bool, int, ptr) =
    job_claim_at(budget_make(CAS_RETRY_LIMIT), v, k_head_acquire(v, RING_JOBS))

fun job_empty(v: wid): bool = k_head_acquire(v, RING_JOBS) = k_tail_acquire(v, RING_JOBS)

(* ---- worker side ---- *)
fun steal_from{k,n:nat | k <= n; n <= POOL_MAX} .<n-k>. (
    w: wid,
    k: int k,
    n: int n
): @(bool, int, ptr) =
    if k < n then let
        val v = (w + k) % n
    in
        if job_empty(v) then
            steal_from(w, k + 1, n)
        else let
            val c = job_claim(v)
        in
            if c.0 then c else steal_from(w, k + 1, n)
        end
    end else
        @(false, 0, the_null_ptr)

(* Whose ring a claimed job came from. *)
datatype ClaimedFrom =
    | FromOwnRing of ()
    | FromOtherRing of ()

(* (claimed, kind, payload, ring) *)
fun claim_any(w: wid): @(bool, int, ptr, ClaimedFrom) = let
    val own = job_claim(w)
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

fun anything_queued_from{k,n:nat | k <= n; n <= POOL_MAX} .<n-k>. (
    w: wid,
    k: int k,
    n: int n
): bool =
    if k < n then (
        if job_empty((w + k) % n) then
            anything_queued_from(w, k + 1, n)
        else
            true
    ) else
        false

(* Whether the hardware counters of a worker run. *)
datatype CounterSwitch =
    | CountersOn of ()
    | CountersOff of ()

fun hw_each{i:nat | i <= 3} .<3-i>. (w: wid, i: int i, sw: CounterSwitch): void =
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

fun hw_publish{i:nat | i <= 3} .<3-i>. (w: wid, i: int i): void =
    if i < 3 then let
        val fd = k_hw_fd(w, i)
        val () =
            if fd >= 0 then
                k_wstat_store(w, STAT_HW + i, k_hw_read(fd))
            else
                ()
    in
        hw_publish(w, i + 1)
    end else
        ()

fun hw_config(i: natLt(3)): int =
    if i = 0 then
        HW_CYCLES
    else if i = 1 then
        HW_INSTRUCTIONS
    else
        HW_CACHE_MISSES

fun hw_open{i:nat | i <= 3} .<3-i>. (w: wid, i: int i, sw: CounterSwitch): void =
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
fun jitter(w: wid): void =
    if reg_int(REG_JITTER) = 0 then
        ()
    else let
        val x = (k_clock_ns() mod 1000003L) + lint_of(w * 7919)
        val y = ((x * 1103515245L + 12345L) mod 2147483647L)
        val pick = (y mod 3L)
    in
        if pick = 0L then
            k_yield()
        else if pick = 1L then
            k_sleep_us(y mod 400L)
        else
            ()
    end

(* The main thread drains results every frame; a full ring only waits. *)
fun push_result{r:nat | r < RINGS}(w: wid, r: int r, kind: int, result: ptr): void =
    if ring_push(w, r, kind, result) then
        ()
    else let
        val () = k_yield()
    in
        push_result(w, r, kind, result)
    end

fun run_one(w: wid, kind: int, payload: ptr, from: ClaimedFrom): void = let
    val () = jitter(w)
    val t0 = k_clock_ns()
    val () = hw_each(w, 0, CountersOn())
    val result = k_run_job(k_context(w), payload)
    val () = hw_each(w, 0, CountersOff())
    val () = hw_publish(w, 0)
    val () = push_result(w, result_ring(kind), kind, result)
    val () = wstat_add(w, STAT_BUSY_NS, k_clock_ns() - t0)
    val () = wstat_add(w, STAT_JOBS, 1L)
in
    case+ from of
    | FromOtherRing() => wstat_add(w, STAT_STEALS, 1L)
    | FromOwnRing() => ()
end

fun spin_found{n:nat} .<n>. (w: wid, n: int n): bool =
    if n = 0 then
        false
    else let
        val () = k_pause()
    in
        if anything_queued_from(w, 0, pool_slots()) then
            true
        else
            spin_found(w, n - 1)
    end

(* Dekker with the producer: it bumps `wake` (seq_cst) after publishing a job,
   then reads `sleeping`; we set `sleeping`, then re-read `wake`. Either we see
   the bump and stay awake, or it sees us asleep and wakes us (futex_wait also
   returns at once if `wake` already moved past `seen`). *)
fun sleep_once(w: wid): void = let
    val seen = k_wake_load(w)
in
    if job_empty(w) then let
        val () = k_sleeping_store(w, uint_of(1))
        val () =
            if k_wake_load(w) = seen then let
                val () = wstat_add(w, STAT_SLEEPS, 1L)
            in
                k_futex_wait(w, seen)
            end else
                ()
    in
        k_sleeping_store(w, uint_of(0))
    end else
        ()
end

fun worker_loop(w: wid): void = let
    val c = claim_any(w)
in
    if c.0 then let
        val () = run_one(w, c.1, c.2, c.3)
    in
        worker_loop(w)
    end else if spin_found(w, SPIN_ROUNDS) then
        worker_loop(w)
    else let
        val () = sleep_once(w)
    in
        worker_loop(w)
    end
end

implement worker_main(arg) = let
    val w = clamp_wid(k_worker_index(arg))
    val () = if k_core(w) >= 0 then k_pin_self(w) else ()
    val () = hw_open(
        w,
        0,
        if reg_int(REG_COUNTERS) <> 0 then
            CountersOn()
        else
            CountersOff()
    )
    val () = k_set_context(w, k_context_open())
    val () = worker_loop(w)
in
    the_null_ptr
end

(* ---- paths and reads (main thread, before or outside the workers) ---- *)
fun path_add{o:nat | o < PATH_BYTES}(off: int o, s: string): natLt(PATH_BYTES) = let
    val s1 = airlock_string(s)
    val n = sz2i(string1_length(s1))
in
    if n < PATH_BYTES then (
        if off + n < PATH_BYTES then let
            val () = k_path_put(off, s1)
        in
            off + n
        end else
            off
    ) else
        off
end

fun path_digit{o:nat | o < PATH_BYTES}(off: int o, d: natLt(10)): natLt(PATH_BYTES) =
    if off + 1 < PATH_BYTES then let
        val () = k_set_path_byte(off, 48 + d)
    in
        off + 1
    end else
        off

(* The digit of n at the place 1, 10, 100 or 1000. *)
fun digit_at{n:nat}{p:pos}(n: int n, place: int p): natLt(10) = quotient(n, place) % 10

(* The decimal digits of a CPU number, most significant first, no leading zeros. *)
fun path_add_int{o:nat | o < PATH_BYTES}{n:nat | n < MAX_CPUS}(
    off: int o,
    n: int n
): natLt(PATH_BYTES) =
    if n >= 1000 then
        path_digit(
            path_digit(
                path_digit(path_digit(off, digit_at(n, 1000)), digit_at(n, 100)),
                digit_at(n, 10)
            ),
            digit_at(n, 1)
        )
    else if n >= 100 then
        path_digit(path_digit(path_digit(off, digit_at(n, 100)), digit_at(n, 10)), digit_at(n, 1))
    else if n >= 10 then
        path_digit(path_digit(off, digit_at(n, 10)), digit_at(n, 1))
    else
        path_digit(off, digit_at(n, 1))

fun path_finish{o:nat | o < PATH_BYTES}(off: int o): void = k_set_path_byte(off, 0)

fun cpu_path(c: cpu, leaf: string): void = let
    val o = path_add(0, "/sys/devices/system/cpu/cpu")
    val o = path_add_int(o, c)
    val o = path_add(o, "/")
in
    path_finish(path_add(o, leaf))
end

fun read_loop{n:nat | n <= TEXT_BYTES} .<TEXT_BYTES-n>. (fd: int, n: int n): natLte(TEXT_BYTES) =
    if n >= TEXT_BYTES then
        n
    else let
        val got = airlock_int(k_read_text(fd, n, TEXT_BYTES - n))
    in
        if got <= 0 then
            n
        else if got <= TEXT_BYTES - n then
            read_loop(fd, n + got)
        else
            n
    end

(* Reads the file named by the path buffer into the text buffer: the byte
   count, or None for a file that cannot be opened (the error stays here). *)
fun read_path(): maybe_len = let
    val fd = k_open_path()
in
    if fd < 0 then
        ~1
    else let
        val n = read_loop(fd, 0)
        val () = k_close(fd)
    in
        n
    end
end

(* The byte at i, 0 past the end of the text. *)
fun text_at{n:nat | n <= TEXT_BYTES}{i:nat | i <= SZ_MAX}(len: int n, i: int i): int =
    if i < len then k_text(i) else 0

fun is_digit(c: int): bool = c >= 48 andalso c <= 57

(* (value, next index): decimal digits from i (none: value 0, next = i). *)
fun parse_digits{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    len: int n,
    i: int i,
    left: int k,
    acc: lint
): @(lint, natLte(n)) =
    if left = 0 then
        @(acc, i)
    else if i < len then let
        val c = airlock_int(k_text(i))
    in
        if c >= 48 then (
            if c <= 57 then
                parse_digits(len, i + 1, left - 1, acc * 10L + lint_of(c - 48))
            else
                @(acc, i)
        ) else
            @(acc, i)
    end else
        @(acc, i)

fun parse_number{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}(
    len: int n,
    i: int i
): @(lint, natLte(n)) = parse_digits(len, i, 18, 0L)

fun skip_spaces{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    len: int n,
    i: int i,
    left: int k
): natLte(n) =
    if left = 0 then
        i
    else if i < len then (
        if k_text(i) = 32 then
            skip_spaces(len, i + 1, left - 1)
        else
            i
    ) else
        i

(* ---- CPU sets ---- *)
fun cpu_word(c: cpu): natLt(CPU_WORDS) = c / 64

fun cpu_bit(c: cpu): ullint = g0uint_lsl_ullint(g0int2uint_int_ullint(1), c % 64)

fun set_clear{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (s: setid, i: int i): void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(s, i, g0int2uint_int_ullint(0))
    in
        set_clear(s, i + 1)
    end else
        ()

fun set_add(s: setid, c: cpu): void = let
    val i = cpu_word(c)
in
    k_set_set_word(s, i, g0uint_lor_ullint(k_set_word(s, i), cpu_bit(c)))
end

fun set_has(s: setid, c: maybe_cpu): bool =
    if c < 0 then
        false
    else
        g0uint_land_ullint(k_set_word(s, cpu_word(c)), cpu_bit(c)) <> g0int2uint_int_ullint(0)

(* How many of the CPUs c.. of the set s are in it, added to acc (the count so far). *)
fun set_count{c:nat | c <= MAX_CPUS}{a:nat | a <= c} .<MAX_CPUS-c>. (
    s: setid,
    c: int c,
    acc: int a
): natLte(MAX_CPUS) =
    if c < MAX_CPUS then (
        if set_has(s, c) then
            set_count(s, c + 1, acc + 1)
        else
            set_count(s, c + 1, acc)
    ) else
        acc

fun set_first{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (s: setid, c: int c): maybe_cpu =
    if c < MAX_CPUS then
        (if set_has(s, c) then c else set_first(s, c + 1))
    else
        ~1

fun set_copy{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (dst: setid, src: setid, i: int i): void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, k_set_word(src, i))
    in
        set_copy(dst, src, i + 1)
    end else
        ()

fun set_and{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (dst: setid, src: setid, i: int i): void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, g0uint_land_ullint(k_set_word(dst, i), k_set_word(src, i)))
    in
        set_and(dst, src, i + 1)
    end else
        ()

fun set_or{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (dst: setid, src: setid, i: int i): void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, g0uint_lor_ullint(k_set_word(dst, i), k_set_word(src, i)))
    in
        set_or(dst, src, i + 1)
    end else
        ()

fun set_to_worker{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (w: wid, src: setid, i: int i): void =
    if i < CPU_WORDS then let
        val () = k_set_cpu_word(w, i, k_set_word(src, i))
    in
        set_to_worker(w, src, i + 1)
    end else
        ()

fun worker_has_cpu(w: wid, c: cpu): bool =
    g0uint_land_ullint(k_cpu_word(w, cpu_word(c)), cpu_bit(c)) <> g0int2uint_int_ullint(0)

fun worker_first_cpu{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (w: wid, c: int c): maybe_cpu =
    if c < MAX_CPUS then (
        if worker_has_cpu(w, c) then
            c
        else
            worker_first_cpu(w, c + 1)
    ) else
        ~1

fun clamp_cpu(v: lint): maybe_cpu =
    if v < 0L then
        ~1
    else if v >= lint_of(MAX_CPUS) then
        ~1
    else
        maybe_below(int_of(v), MAX_CPUS)

(* left: CPUs that can still be added; clamp_cpu stops the walk at MAX_CPUS anyway. *)
fun add_range_left{k:nat} .<k>. (left: int k, s: setid, a: lint, b: lint): void =
    if left = 0 then
        ()
    else if a > b then
        ()
    else let
        val c = clamp_cpu(a)
    in
        if c >= 0 then let
            val () = set_add(s, c)
        in
            add_range_left(left - 1, s, a + 1L, b)
        end else
            ()
    end

fun add_range(s: setid, a: lint, b: lint): void = add_range_left(MAX_CPUS, s, a, b)

fun range_end{n:nat | n <= TEXT_BYTES}{j:nat | j <= n}(
    len: int n,
    j: int j,
    a: lint
): @(lint, natLte(n)) =
    if j < len then (
        if k_text(j) = 45 then
            parse_number(len, j + 1)
        else
            @(a, j)
    ) else
        @(a, j)

(* "0-5,12-17\n" into set s; the list is bounded by the text length. *)
fun parse_list{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    s: setid,
    len: int n,
    i: int i,
    left: int k
): void =
    if left = 0 then
        ()
    else if not(is_digit(text_at(len, i))) then
        ()
    else let
        val @(a, j) = parse_number(len, i)
        val @(b, j) = range_end(len, j, a)
        val () = add_range(s, a, if b - a > 4096L then a + 4096L else b)
    in
        if j < len then (
            if k_text(j) = 44 then
                parse_list(s, len, j + 1, left - 1)
            else
                ()
        ) else
            ()
    end

fun read_cpu_list(s: setid): bool = let
    val () = set_clear(s, 0)
    val len = read_path()
in
    if len >= 0 then let
        val () = parse_list(s, len, 0, len)
    in
        true
    end else
        false
end

fun cpu_list(c: cpu, leaf: string, s: setid): bool = let
    val () = cpu_path(c, leaf)
in
    read_cpu_list(s)
end

(* ---- topology ---- *)
fun l2_size_bytes(c: cpu): lint = let
    val () = cpu_path(c, "cache/index2/size")
    val len = read_path()
in
    if len < 0 then
        0L
    else let
        val @(v, j) = parse_number(len, 0)
        val unit = text_at(len, j)
    in
        if unit = 75 orelse unit = 107 then
            v * 1024L
        else if unit = 77 orelse unit = 109 then
            v * 1048576L
        else
            v
    end
end

(* How many CPUs the sysfs list `leaf` of CPU c names: 1 when the file cannot be read. *)
fun cpus_listed(c: cpu, leaf: string): natLte(MAX_CPUS) =
    if cpu_list(c, leaf, SET_TMP) then
        set_count(SET_TMP, 0, 0)
    else
        1

(* The CPUs of an L2 per thread of a core: how many cores share it. *)
fun shared_by(sharers: natLte(MAX_CPUS), threads: natLte(MAX_CPUS)): natLte(MAX_CPUS) =
    if threads >= 1 then
        quotient(sharers, threads)
    else
        sharers

(* Bytes of L2 per worker sharing it (Intel E-core clusters share one L2). *)
fun l2_share(c: cpu): natLte(CHUNK_SHARE_MAX) = let
    val sized = l2_size_bytes(c)
    val bytes: lint =
        if sized > 0L then
            sized
        else let
            val v = k_l2_bytes()
        in
            if v > 0L then v else lint_of(DEFAULT_L2_BYTES)
        end
    val sharers = cpus_listed(c, "cache/index2/shared_cpu_list")
    (* SMT siblings share the core's L2 but only one of them runs a worker. *)
    val threads = cpus_listed(c, "topology/thread_siblings_list")
    val on_l2 = shared_by(sharers, threads)
    val share: lint = g0int_div_lint(bytes, lint_of(if on_l2 >= 1 then on_l2 else 1))
in
    clamp_to(
        int_of(
            if share < lint_of(CHUNK_SHARE_MAX) then
                share
            else
                lint_of(CHUNK_SHARE_MAX)
        ),
        CHUNK_SHARE_MAX
    )
end

fun copy_cgroup{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{o:nat | o < PATH_BYTES}{k:nat} .<k>. (
    len: int n,
    i: int i,
    off: int o,
    left: int k
): natLt(PATH_BYTES) =
    if left = 0 then
        off
    else if i < len then let
        val c = k_text(i)
    in
        if c = 0 orelse c = 10 then
            off
        else if off + 1 < PATH_BYTES then let
            val () = k_set_path_byte(off, c)
        in
            copy_cgroup(len, i + 1, off + 1, left - 1)
        end else
            off
    end else
        off

(* CPUs the cgroup quota allows (cgroup v2 cpu.max "quota period"), or 0 = no limit. *)
fun cpu_quota(): int = let
    val qlen = read_path()
in
    if qlen < 0 then
        0
    else if text_at(qlen, 0) = 109 then
        0
    else let
        val @(q, j) = parse_number(qlen, 0)
        val @(period, _) = parse_number(qlen, skip_spaces(qlen, j, 8))
    in
        if q > 0L andalso period > 0L then
            int_of((q + period - 1L) / period)
        else
            0
    end
end

fun cgroup_cpus(): int = let
    val () = path_finish(path_add(0, "/proc/self/cgroup"))
    val len = read_path()
in
    if len < 3 then
        0
    else if text_at(len, 0) = 48 andalso text_at(len, 1) = 58 andalso text_at(len, 2) = 58 then let
        val o = path_add(0, "/sys/fs/cgroup")
        val o = copy_cgroup(len, 3, o, len)
        val () = path_finish(path_add(o, "/cpu.max"))
    in
        cpu_quota()
    end else
        0
end

(* Which cores a scan visits: those in the main thread's L3 domain first, then the rest. *)
datatype ScanPass =
    | MainL3Cores of ()
    | OtherCores of ()

(* Physical cores in the affinity mask except the main thread's, cores in the
   main thread's L3 domain first; core n's CPUs go to worker n. *)
fun scan_cores{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (
    c: int c,
    pass: ScanPass,
    self: maybe_cpu,
    n: natLte(POOL_MAX)
): natLte(POOL_MAX) =
    if c >= MAX_CPUS then
        n
    else if n >= POOL_MAX then
        n
    else if not(set_has(SET_ALLOWED, c)) orelse set_has(SET_SEEN, c) then
        scan_cores(c + 1, pass, self, n)
    else if (
        case+ pass of
          MainL3Cores() => not(set_has(SET_MAIN_L3, c))
        | OtherCores() => set_has(SET_MAIN_L3, c)
    )
    then
        scan_cores(c + 1, pass, self, n)
    else let
        val () =
            if cpu_list(c, "topology/thread_siblings_list", SET_SIBLINGS) then
                ()
            else let
                val () = set_clear(SET_SIBLINGS, 0)
            in
                set_add(SET_SIBLINGS, c)
            end
        val () = set_and(SET_SIBLINGS, SET_ALLOWED, 0)
        val () = set_or(SET_SEEN, SET_SIBLINGS, 0)
    in
        if set_has(SET_SIBLINGS, self) then
            scan_cores(c + 1, pass, self, n)
        else let
            val () = set_to_worker(n, SET_SIBLINGS, 0)
        in
            scan_cores(c + 1, pass, self, n + 1)
        end
    end

(* The CPU the main thread runs on: what the system answered, else the first allowed CPU. *)
fun main_cpu(got: int): maybe_cpu =
    if got < 0 then
        set_first(SET_ALLOWED, 0)
    else
        maybe_below(got, MAX_CPUS)

fun list_cores(): natLte(POOL_MAX) = let
    val () = set_clear(SET_ALLOWED, 0)
    (* A failed call leaves the set empty: no free core, so no worker. *)
    val _ = k_getaffinity(SET_ALLOWED)
    val () = set_clear(SET_SEEN, 0)
    val got = k_getcpu()
    val self = main_cpu(got)
    val () =
        if self < 0 then
            set_copy(SET_MAIN_L3, SET_ALLOWED, 0)
        else if cpu_list(self, "cache/index3/shared_cpu_list", SET_MAIN_L3) then
            ()
        else
            set_copy(SET_MAIN_L3, SET_ALLOWED, 0)
    val n = scan_cores(0, MainL3Cores(), self, 0)
in
    scan_cores(0, OtherCores(), self, n)
end

(* The CPU a worker's cache share is measured on: its own, else CPU 0. *)
fun cpu_or_first(core: maybe_cpu): cpu = if core >= 0 then core else 0

fun worker_core(w: wid, cores: int): maybe_cpu = if w < cores then worker_first_cpu(w, 0) else ~1

fun setup_worker{i:nat | i <= POOL_MAX} .<POOL_MAX-i>. (i: int i, wanted: int, cores: int): void =
    if i >= POOL_MAX then
        ()
    else if i < wanted then let
        (* More workers than free cores (forced by env): unassigned extras. *)
        val core = worker_core(i, cores)
        val () =
            if i < cores then
                ()
            else let
                val () = set_clear(SET_TMP, 0)
            in
                set_to_worker(i, SET_TMP, 0)
            end
        val () = k_set_core(i, core)
        val c = cpu_or_first(core)
        val () = k_set_chunk(i, quotient(l2_share(c), 2))
        val () = k_set_context(i, the_null_ptr)
    in
        setup_worker(i + 1, wanted, cores)
    end else
        ()

fun start_workers{i:nat | i <= POOL_MAX} .<POOL_MAX-i>. (i: int i, wanted: int): natLte(POOL_MAX) =
    if i >= POOL_MAX then
        i
    else if i >= wanted then
        i
    else if k_thread_start(i) = 0 then let
        val () = k_thread_clock(i)
    in
        start_workers(i + 1, wanted)
    end else
        i

(* The cores the cgroup quota leaves: the main thread takes one of its CPUs. *)
fun quota_cores{q:int}(cores: natLte(POOL_MAX), quota: int q): natLte(POOL_MAX) =
    if quota > 0 then (
        if cores > quota - 1 then
            (if quota - 1 > 0 then quota - 1 else 0)
        else
            cores
    ) else
        cores

(* The forced count (config size + 1; 0: automatic), else one worker per core, at most
   AUTO_WORKERS_MAX. *)
fun wanted_workers{f:int}(n: natLte(POOL_MAX), forced: int f): natLte(POOL_MAX) =
    if forced > 0 then (
        if forced - 1 > POOL_MAX then
            POOL_MAX
        else
            forced - 1
    ) else if n > AUTO_WORKERS_MAX then
        AUTO_WORKERS_MAX
    else
        n

fun pool_start(): void = let
    val cores = list_cores()
    val () = set_reg_int(REG_HOST_CORES, cores)
    val quota = airlock_int(cgroup_cpus())
    val n = quota_cores(cores, quota)
    val wanted = wanted_workers(n, airlock_int(reg_int(REG_FORCED)))
    val tick = k_clk_tck()
    val () = k_set_reg(
        REG_TICK_NS,
        if tick > 0L then
            1000000000L / tick
        else
            10000000L
    )
in
    if wanted < 1 then
        ()
    else let
        val () = set_reg_int(REG_SLOTS, wanted)
        val () = setup_worker(0, wanted, cores)
        (* The main thread is claimed before any worker can ask. *)
        val _ = thread_is_main()
    in
        set_reg_int(REG_COUNT, start_workers(0, wanted))
    end
end

(* The configuration from the shell. Registers in line 0 are written only while no worker
   exists (the pool is not started); the main thread's wrap/search switches any time. *)
implement workers_configure(config) = let
    val () =
        if k_pool_state() = 0 then let
            val () = set_reg_int(REG_FORCED, if config.size_auto then 0 else config.size + 1)
            val () = set_reg_int(REG_JITTER, if config.jitter then 1 else 0)
        in
            set_reg_int(REG_COUNTERS, if config.counters then 1 else 0)
        end else
            println!(
                "event=workers_configure status=rejected reason=pool_started fallback=running_pool"
            )
    val () = set_reg_int(REG_WRAP_OFF, if config.wrap then 0 else 1)
in
    set_reg_int(REG_SEARCH_OFF, if config.search then 0 else 1)
end

implement workers_set_wrap(on) =
    set_reg_int(
        REG_WRAP_OFF,
        case+ on of
        | On() => 0
        | Off() => 1
    )

implement workers_set_search(on) =
    set_reg_int(
        REG_SEARCH_OFF,
        case+ on of
        | On() => 0
        | Off() => 1
    )

implement workers_set_search_limit(limit) = set_reg_int(REG_SEARCH_LIMIT, limit)

implement search_worker_limit() = reg_int(REG_SEARCH_LIMIT)

implement workers_host_cores() = reg_int(REG_HOST_CORES)

fun flat_size(size: int): [n:nat | n <= 32] int(n) = let
    val n = airlock_int(size)
in
    if n >= 0 then (
        if n <= POOL_MAX then
            n
        else let
            val () = contract_halt_die("workers_configure size above the pool limit")
        in
            0
        end
    ) else
        0
end

implement workers_configure_flat(size, jitter, counters, wrap, search) =
    workers_configure(@{
        size_auto = size < 0,
        size = flat_size(size),
        jitter = jitter <> 0,
        counters = counters <> 0,
        wrap = wrap <> 0,
        search = search <> 0
    })

fun await_pool(): void =
    if k_pool_state() = 2 then
        ()
    else let
        val () = k_yield()
    in
        await_pool()
    end

implement workers_ensure() =
    if k_pool_state() = 2 then
        pool_count()
    else if k_pool_claim() then let
        val () = pool_start()
        val () = k_pool_ready()
    in
        pool_count()
    end else let
        val () = await_pool()
    in
        pool_count()
    end

implement workers_count() = pool_count()

(* ---- availability (main thread) ---- *)
fun clear_sample{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (c: int c): void =
    if c < MAX_CPUS then let
        val () = k_set_cpu_busy(SAMPLE_NOW, c, 0L)
        val () = k_set_cpu_total(SAMPLE_NOW, c, 0L)
    in
        clear_sample(c + 1)
    end else
        ()

fun keep_sample{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (c: int c): void =
    if c < MAX_CPUS then let
        val () = k_set_cpu_busy(SAMPLE_PREV, c, k_cpu_busy(SAMPLE_NOW, c))
        val () = k_set_cpu_total(SAMPLE_PREV, c, k_cpu_total(SAMPLE_NOW, c))
    in
        keep_sample(c + 1)
    end else
        ()

(* Eight tick fields after "cpuN": user nice system idle iowait irq softirq steal. `field` is
   how many are read, so field + left stays 8. *)
fun parse_ticks{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat}{f:nat | f + k <= 8} .<k>. (
    len: int n,
    i: int i,
    left: int k,
    busy: lint,
    total: lint,
    field: int f
): @(natLte(8), lint, lint, natLte(n)) =
    if left = 0 then
        @(field, busy, total, i)
    else let
        val j = skip_spaces(len, i, 64)
    in
        if not(is_digit(text_at(len, j))) then
            @(field, busy, total, j)
        else let
            val @(v, next) = parse_number(len, j)
            val counted = field <> 3 andalso field <> 4
        in
            parse_ticks(
                len,
                next,
                left - 1,
                if counted then busy + v else busy,
                total + v,
                field + 1
            )
        end
    end

fun skip_line{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    len: int n,
    i: int i,
    left: int k
): natLte(n) =
    if left = 0 then
        i
    else if i >= len then
        i
    else if k_text(i) = 10 then
        i + 1
    else
        skip_line(len, i + 1, left - 1)

(* The ticks of the "cpuN" row whose number starts at j. *)
fun read_cpu_row{n:nat | n <= TEXT_BYTES}{j:nat | j <= n}(len: int n, j: int j): void = let
    val @(id, j) = parse_number(len, j)
    val @(fields, busy, total, _) = parse_ticks(len, j, 8, 0L, 0L, 0)
    val c = clamp_cpu(id)
in
    if fields <> 8 then
        ()
    else if c >= 0 then let
        val () = k_set_cpu_busy(SAMPLE_NOW, c, busy)
    in
        k_set_cpu_total(SAMPLE_NOW, c, total)
    end else
        ()
end

fun parse_stat{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    len: int n,
    i: int i,
    left: int k
): void =
    if left = 0 then
        ()
    else if i >= len then
        ()
    else let
        val () =
            if i + 3 < len then (
                if text_at(len, i) = 99
                    andalso text_at(len, i + 1) = 112
                    andalso text_at(len, i + 2) = 117
                    andalso is_digit(text_at(len, i + 3))
                then
                    read_cpu_row(len, i + 3)
                else
                    ()
            ) else
                ()
    in
        parse_stat(len, skip_line(len, i, len), left - 1)
    end

fun read_proc_stat(): bool = let
    val () = clear_sample(0)
    val () = path_finish(path_add(0, "/proc/stat"))
    val len = read_path()
in
    if len >= 0 then let
        val () = parse_stat(len, 0, len)
    in
        true
    end else
        false
end

fun core_ticks{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (
    w: wid,
    c: int c,
    busy: lint,
    span: lint
): @(lint, lint) =
    if c < MAX_CPUS then (
        if worker_has_cpu(w, c) then
            core_ticks(
                w,
                c + 1,
                busy + (k_cpu_busy(SAMPLE_NOW, c) - k_cpu_busy(SAMPLE_PREV, c)),
                span + (k_cpu_total(SAMPLE_NOW, c) - k_cpu_total(SAMPLE_PREV, c))
            )
        else
            core_ticks(w, c + 1, busy, span)
    ) else
        @(busy, span)

(* Whether the busy time of a worker's CPUs between the two samples can be read. *)
datatype CoreSample =
    | CoreMeasured of ()
    | CoreUnmeasured of ()

fun measure_core(w: wid, sample: CoreSample): @(lint, lint) =
    case+ sample of
    | CoreMeasured() => core_ticks(w, 0, 0L, 0L)
    | CoreUnmeasured() => @(0L, 0L)

(* A core is free for us when other programs used less than half of it since
   the last sample; our own worker's time on that core does not count. *)
fun judge_workers{i:nat | i <= POOL_MAX}{a:nat | a <= i} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    ok: bool,
    sampled: lint,
    active: int a
): natLte(POOL_MAX) =
    if i < n then let
        val mine = k_thread_cpu_ns(i)
        val tick = k_reg(REG_TICK_NS)
        val measured = ok andalso sampled <> 0L andalso k_core(i) >= 0
        val @(busy, span) = measure_core(
            i,
            if measured then
                CoreMeasured()
            else
                CoreUnmeasured()
        )
        val foreign = busy * tick - (mine - k_cpu_ns_seen(i))
        val free = span <= 0L orelse foreign * 2L < span * tick
        val () = k_set_active(i, if free then 1 else 0)
        val () = k_set_cpu_ns_seen(i, mine)
    in
        if free then
            judge_workers(i + 1, n, ok, sampled, active + 1)
        else
            judge_workers(i + 1, n, ok, sampled, active)
    end else
        active

fun refresh_load(): void = let
    val now = k_clock_ns()
    val sampled = k_reg(REG_LOAD_SAMPLED_AT)
in
    if sampled <> 0L andalso now - sampled < LOAD_SAMPLE_NS then
        ()
    else let
        val ok = read_proc_stat()
        val n = pool_count()
        val active = judge_workers(0, n, ok, sampled, 0)
        val active: natLte(POOL_MAX) =
            if active = 0 andalso n > 0 then let
                val () = k_set_active(0, 1)
            in
                1
            end else
                active
        val () = set_reg_int(REG_ACTIVE_COUNT, active)
        val () = keep_sample(0)
    in
        k_set_reg(REG_LOAD_SAMPLED_AT, now)
    end
end

implement workers_active() =
    if workers_ensure() = 0 then
        0
    else let
        val () = refresh_load()
    in
        reg_int(REG_ACTIVE_COUNT)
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

fun min_chunk{i:nat | i <= POOL_MAX} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    best: int
): int =
    if i < n then let
        val c = k_chunk(i)
    in
        min_chunk(i + 1, n, if c > 0 andalso c < best then c else best)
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
        val tail = k_tail_relaxed(w, RING_JOBS)
    in
        if ring_room(tail, k_head_cache(w, RING_JOBS)) then
            true
        else let
            val () = k_set_head_cache(w, RING_JOBS, k_head_acquire(w, RING_JOBS))
        in
            ring_room(tail, k_head_cache(w, RING_JOBS))
        end
    end
end

implement workers_queued(worker) = let
    val w = started_worker(worker)
in
    if w < 0 then
        0
    else
        g0uint2int_uint_int(g0uint_sub_uint(
            k_tail_relaxed(w, RING_JOBS),
            k_head_acquire(w, RING_JOBS)
        ))
end

fun valid_kind(kind: int): bool = kind = WORKER_JOB_WRAP orelse kind = WORKER_JOB_SEARCH

implement workers_submit(worker, kind, job) = let
    val w = started_worker(worker)
in
    if w < 0 then
        contract_halt_die("submit target")
    else if not(valid_kind(kind)) then
        contract_halt_die("submit kind")
    else if not(ring_push(w, RING_JOBS, kind, job)) then
        contract_halt_die("submit without room")
    else let
        val () = k_wake_bump(w)
    in
        if k_sleeping_load(w) <> uint_of(0) then
            k_futex_wake(w)
        else
            ()
    end
end

implement workers_has_result(worker, kind) = let
    val w = started_worker(worker)
in
    if w < 0 then
        false
    else if not(valid_kind(kind)) then
        false
    else let
        val r = result_ring(kind)
        val head = k_head_relaxed(w, r)
    in
        if head <> k_tail_cache(w, r) then
            true
        else let
            val () = k_set_tail_cache(w, r, k_tail_acquire(w, r))
        in
            head <> k_tail_cache(w, r)
        end
    end
end

implement workers_take(worker, kind) = let
    val w = started_worker(worker)
in
    if w < 0 then let
        val () = contract_halt_die("take target")
    in
        the_null_ptr
    end else if not(valid_kind(kind)) then let
        val () = contract_halt_die("take kind")
    in
        the_null_ptr
    end else if not(workers_has_result(w, kind)) then let
        val () = contract_halt_die("take without result")
    in
        the_null_ptr
    end else let
        val r = result_ring(kind)
        val head = k_head_relaxed(w, r)
        val payload = k_slot_payload(w, r, ring_index(head))
        val () = k_head_release(w, r, g0uint_add_uint(head, uint_of(1)))
    in
        payload
    end
end

(* Sums over the pool, for tests and benchmarks. *)
fun total_field(field: int): natLt(WSTATS) =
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

fun sum_field{i:nat | i <= POOL_MAX}{f:nat | f < WSTATS} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    f: int f,
    acc: lint
): lint =
    if i < n then
        sum_field(i + 1, n, f, acc + k_wstat(i, f))
    else
        acc

implement workers_total(field) =
    g0int2int_lint_llint(sum_field(0, pool_count(), total_field(field), 0L))

implement visual_next_build() = k_visual_next_build()

(* ---- main-thread dispatch record for background line shaping ---- *)
implement wrap_plan(document, build, start) = let
    val fresh = not(k_wrap_document() = document) orelse reg_int(REG_WRAP_BUILD) <> build
    val () =
        if fresh then let
            val () = k_set_wrap_document(document)
            val () = set_reg_int(REG_WRAP_BUILD, build)
            val () = set_reg_int(REG_WRAP_START, start)
        in
            set_reg_int(REG_WRAP_CURSOR, 0)
        end else
            ()
in
    reg_int(REG_WRAP_CURSOR)
end

implement wrap_set_cursor(cursor) = set_reg_int(REG_WRAP_CURSOR, cursor)

implement wrap_start() = reg_int(REG_WRAP_START)

fun pick{i:nat | i <= POOL_MAX}{b:int | b >= ~1; b < POOL_MAX} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    cap: int,
    best: int b,
    depth: int
): [r:int | r >= ~1; r < POOL_MAX] int(r) =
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

implement wrap_sent(worker) = reg_bump(REG_WRAP_TOTAL, 1)

implement wrap_received(worker) = reg_bump(REG_WRAP_TOTAL, ~1)

implement wrap_outstanding() = reg_int(REG_WRAP_TOTAL)

implement wrap_disable() = set_reg_int(REG_WRAP_DISABLED, 1)

implement wrap_enabled() =
    reg_int(REG_WRAP_DISABLED) = 0 andalso reg_int(REG_WRAP_OFF) = 0 andalso workers_ensure() > 0

(* ---- main-thread plan for parallel literal search ----
   One search runs at a time. Its files are split into chunks (first file of
   each chunk); finished chunk results that arrive ahead of their turn are
   parked until every earlier chunk has been merged. *)
fun search_chunk_count(): natLte(SEARCH_CHUNKS) =
    clamp_to(reg_int(REG_SEARCH_CHUNKS), SEARCH_CHUNKS)

fun planned_chunk(chunk: int): maybe_chunk = maybe_below(chunk, search_chunk_count())

fun clear_parked{i:nat | i <= SEARCH_CHUNKS} .<SEARCH_CHUNKS-i>. (i: int i): void =
    if i < SEARCH_CHUNKS then let
        val () = k_set_parked(i, the_null_ptr)
    in
        clear_parked(i + 1)
    end else
        ()

implement search_begin(capacity) = let
    val () = reg_bump(REG_SEARCH_GENERATION, 1)
    val () = set_reg_int(REG_SEARCH_ACTIVE, 1)
    val () = set_reg_int(REG_SEARCH_CHUNKS, 0)
    val () = set_reg_int(REG_SEARCH_DISPATCHED, 0)
    val () = set_reg_int(REG_SEARCH_MERGED, 0)
    val () = set_reg_int(
        REG_SEARCH_CAPACITY,
        if capacity < 1 then
            1
        else if capacity > SEARCH_CHUNKS then
            SEARCH_CHUNKS
        else
            capacity
    )
    val () = clear_parked(0)
in
    reg_int(REG_SEARCH_GENERATION)
end

implement search_plan_push(first_file) = let
    val n = search_chunk_count()
in
    if n >= reg_int(REG_SEARCH_CAPACITY) then
        ()
    else if n < SEARCH_CHUNKS then let
        val () = k_set_search_first(n, first_file)
    in
        set_reg_int(REG_SEARCH_CHUNKS, n + 1)
    end else
        ()
end

implement search_plan_close(files) = k_set_search_first(search_chunk_count(), files)

implement search_generation() = reg_int(REG_SEARCH_GENERATION)

implement search_active() = reg_int(REG_SEARCH_ACTIVE) <> 0

implement search_finish() = set_reg_int(REG_SEARCH_ACTIVE, 0)

implement search_chunks() = search_chunk_count()

implement search_first(chunk) = let
    val c = airlock_int(chunk)
    val n = search_chunk_count()
in
    if c < 0 then
        0
    else if c <= n then
        k_search_first(c)
    else
        0
end

implement search_dispatched() = reg_int(REG_SEARCH_DISPATCHED)

implement search_set_dispatched(n) = set_reg_int(REG_SEARCH_DISPATCHED, n)

implement search_merged() = reg_int(REG_SEARCH_MERGED)

implement search_set_merged(n) = set_reg_int(REG_SEARCH_MERGED, n)

implement search_has_parked(chunk) = let
    val c = planned_chunk(chunk)
in
    if c >= 0 then
        ptr_isnot_null(k_parked(c))
    else
        false
end

implement search_park_raw(chunk, result) = let
    val c = planned_chunk(chunk)
in
    if c < 0 then
        contract_halt_die("search park slot")
    else if ptr_isnot_null(k_parked(c)) then
        contract_halt_die("search park slot taken")
    else
        k_set_parked(c, result)
end

implement search_unpark_raw(chunk) = let
    val c = planned_chunk(chunk)
in
    if c < 0 then let
        val () = contract_halt_die("search unpark slot")
    in
        the_null_ptr
    end else let
        val p = k_parked(c)
    in
        if ptr_is_null(p) then let
            val () = contract_halt_die("search unpark empty slot")
        in
            the_null_ptr
        end else let
            val () = k_set_parked(c, the_null_ptr)
        in
            p
        end
    end
end

implement search_sent() = reg_bump(REG_SEARCH_INFLIGHT, 1)

implement search_got() = reg_bump(REG_SEARCH_INFLIGHT, ~1)

implement search_inflight() = reg_int(REG_SEARCH_INFLIGHT)

implement search_parallel_enabled() = reg_int(REG_SEARCH_OFF) = 0 andalso workers_ensure() > 0
