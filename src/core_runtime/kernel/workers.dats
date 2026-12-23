(* Worker pool (see core_runtime/workers.sats), pure ATS2 over the root cells,
   atomics and syscalls of kernel.cats. Every worker, ring, slot, CPU, register
   and buffer index reaching a macro is a static natural number below its
   table size; syscall results are checked before use (open/read failures read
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
#define REG_TICK_NS 35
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

typedef HwConfig = natLte(HW_CACHE_MISSES)

(* A worker's share of its L2 stays below 1 GiB (a chunk is half of it). *)
#define CHUNK_SHARE_MAX 1073741824

typedef wid = natLt(POOL_MAX)
typedef rid = natLt(RINGS)
typedef cpu = natLt(MAX_CPUS)
typedef setid = natLt(CPU_SETS)
(* The bytes a file holds in the text buffer, ~1 for a file that could not be opened. *)
typedef maybe_len = [i:int | i >= ~1; i <= TEXT_BYTES] int i
(* A character the parsers of the text buffer look for. *)
typedef Ascii = [c:pos | c < 128] int(c)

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
(* Nanoseconds per clock tick: 10^9 over the ticks per second, 0 past 10^9 of them *)
stadef TICK_NS_MAX = 1000000000
typedef RegTick = [v:nat | v <= TICK_NS_MAX] llint(v)
(* A line of the wrap sweep, or a count of them *)
typedef RegLine = [v:nat | v <= SZ_MAX] llint(v)
(* A count of jobs in flight or of searches begun, or the search's job limit *)
typedef RegTally = [v:nat | v <= I32_MAX] llint(v)
(* The build number the wrap record holds: any int, only compared *)
typedef RegBuild = [v:int | I32_MIN <= v; v <= I32_MAX] llint(v)

(* A decimal number of at most 18 digits (parse_number), and the end of a CPU range after it. *)
stadef PARSED_LIMIT = 1000000000000000000
typedef Parsed = [v:nat | v < PARSED_LIMIT] llint(v)
typedef RangeEnd = [v:nat | v < PARSED_LIMIT + 4096] llint(v)
(* The bytes of an L2 cache as read: held at 2^50 (clamp: a share is at most CHUNK_SHARE_MAX = 2^30
   per worker and at most MAX_CPUS = 2^10 workers share one cache, so any size from 2^50 up gives
   the same share). *)
stadef L2_BYTES_CAP = 1125899906842624

macdef L2_BYTES_CAP_VALUE = 1125899906842624LL

typedef L2Bytes = [v:pos | v <= L2_BYTES_CAP] llint(v)
(* A sum of tick differences of a core's CPUs between two /proc/stat samples, held at 2^32 ticks
   either way (clamp: 2^32 ticks of USER_HZ = 100 are 497 days between two samples; times a tick of
   at most TICK_NS_MAX nanoseconds, and twice that, it still fits 64 bits). *)
stadef TICK_SUM_CAP = 4294967296

macdef TICK_SUM_CAP_VALUE = 4294967296LL

typedef TickSum = [v:int | ~TICK_SUM_CAP <= v; v <= TICK_SUM_CAP] llint(v)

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
extern fun k_cpu_word{w,i:nat | w < POOL_MAX; i < CPU_WORDS}(
    w: int w,
    i: int i
):<!ref> ullint = "mac#anth_k_cpu_word"
extern fun k_set_cpu_word{w,i:nat | w < POOL_MAX; i < CPU_WORDS}(
    w: int w,
    i: int i,
    v: ullint
):<!wrt> void = "mac#anth_k_set_cpu_word"
extern fun k_core{w:nat | w < POOL_MAX}(w: int w):<!ref> int = "mac#anth_k_core"
extern fun k_set_core{w:nat | w < POOL_MAX}(w: int w, v: int):<!wrt> void = "mac#anth_k_set_core"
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
extern fun k_reg_tick(i: int REG_TICK_NS):<!ref> RegTick = "mac#anth_k_reg"
extern fun k_set_reg_tick(i: int REG_TICK_NS, v: RegTick):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_reg_sampled(i: int REG_LOAD_SAMPLED_AT):<!ref> Instant = "mac#anth_k_reg"
extern fun k_set_reg_sampled(
    i: int REG_LOAD_SAMPLED_AT,
    v: Instant
):<!wrt> void = "mac#anth_k_set_reg"
extern fun k_wrap_document():<!ref> ptr = "mac#anth_k_wrap_document"
extern fun k_set_wrap_document(p: ptr):<!wrt> void = "mac#anth_k_set_wrap_document"
extern fun k_set_word{s,i:nat | s < CPU_SETS; i < CPU_WORDS}(
    s: int s,
    i: int i
):<!wrt> ullint = "mac#anth_k_set_word"
extern fun k_set_set_word{s,i:nat | s < CPU_SETS; i < CPU_WORDS}(
    s: int s,
    i: int i,
    v: ullint
):<!wrt> void = "mac#anth_k_set_set_word"
(* The /proc/stat tick sums per CPU, written only as Count64 (read_cpu_row, keep_sample). *)
extern fun k_cpu_busy{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c
):<!ref> Count64 = "mac#anth_k_cpu_busy"
extern fun k_set_cpu_busy{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c,
    v: Count64
):<!wrt> void = "mac#anth_k_set_cpu_busy"
extern fun k_cpu_total{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c
):<!ref> Count64 = "mac#anth_k_cpu_total"
extern fun k_set_cpu_total{t,c:nat | t < 2; c < MAX_CPUS}(
    t: int t,
    c: int c,
    v: Count64
):<!wrt> void = "mac#anth_k_set_cpu_total"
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
extern fun k_set_path_byte{i:nat | i < PATH_BYTES}(
    i: int i,
    c: int
):<!wrt> void = "mac#anth_k_set_path_byte"
extern fun k_path_put{o,n:nat | o + n < PATH_BYTES}(
    off: int o,
    s: string n
):<!wrt> void = "mac#anth_k_path_put"
extern fun k_thread_start{w:nat | w < POOL_MAX}(w: int w):<!wrt> int = "mac#anth_k_thread_start"
extern fun k_thread_clock{w:nat | w < POOL_MAX}(w: int w):<!wrt> void = "mac#anth_k_thread_clock"
extern fun k_thread_cpu_ns{w:nat | w < POOL_MAX}(w: int w):<!ref> I64 = "mac#anth_k_thread_cpu_ns"
extern fun k_pin_self{w:nat | w < POOL_MAX}(w: int w):<!wrt> void = "mac#anth_k_pin_self"
extern fun k_worker_index(arg: ptr):<> int = "mac#anth_k_worker_index"
extern fun k_yield():<!wrt> void = "mac#anth_k_yield"
extern fun k_sleep_us(us: llint):<!wrt> void = "mac#anth_k_sleep_us"
extern fun k_hw_open(config: HwConfig):<!wrt> int = "mac#anth_k_hw_open"
extern fun k_hw_enable(fd: int):<!wrt> void = "mac#anth_k_hw_enable"
extern fun k_hw_disable(fd: int):<!wrt> void = "mac#anth_k_hw_disable"
extern fun k_hw_read(fd: int):<!ref> I64 = "mac#anth_k_hw_read"
extern fun k_die(msg: string):<!wrt> void = "mac#anth_k_die"
(* The box's own WorkerJob(k) tag selects the work (worker_jobs.dats). *)
extern fun k_run_job(context: ptr, job: ptr):<1> ptr = "mac#anth_k_run_job"
extern fun k_context_open():<1> ptr = "mac#anth_k_context_open"

(* ---- what the kernel reports (main thread) ---- *)
(* The capability to read what the kernel reports about the machine: the sysfs and procfs files
   (topology, cache sizes, the cgroup quota, /proc/stat), sysconf, the affinity mask and the CPU
   the thread runs on. A linear proof, erased at compile time: only the two entries that probe the
   machine open it (pool_start, refresh_load) and close it when they are done, and every read of
   those values asks for it, so no other code of the pool reaches them. Each value is turned into a
   typed one where it is read (kernel_byte, read_path, kernel_cpu, kernel_ticks_per_second,
   kernel_l2_bytes; the cgroup quota once, cgroup_cpus); nothing inside checks it again. *)
dataview KernelIo =
    | KernelIoOpen of ()

prfn kernel_io_close(pf: KernelIo): void = let
    prval KernelIoOpen() = pf
in
end

local
    extern fun k_text{i:nat | i < TEXT_BYTES}(i: int i):<!ref> int = "mac#anth_k_text"
    extern fun k_open_path():<!wrt> I32 = "mac#anth_k_open_path"
    extern fun k_read_text{o,n:nat | o + n <= TEXT_BYTES}(
        fd: int,
        off: int o,
        n: int n
    ):<!wrt> I32 = "mac#anth_k_read_text"
    extern fun k_close(fd: int):<!wrt> void = "mac#anth_k_close"
    extern fun k_getaffinity{s:nat | s < CPU_SETS}(s: int s):<!wrt> int = "mac#anth_k_getaffinity"
    extern fun k_getcpu():<!ref> int = "mac#anth_k_getcpu"
    extern fun k_clk_tck():<!ref> I64 = "mac#anth_k_clk_tck"
    extern fun k_l2_bytes():<!ref> I64 = "mac#anth_k_l2_bytes"
in
    (* The byte at i of the text buffer, as the C int it is (c_int_is_32_bits). *)
    fn kernel_byte{i:nat | i < TEXT_BYTES}(pf: !KernelIo | i: int i):<!ref> I32 =
        int_of_llint(llint_of_any_int(k_text(i)))

    (* What is left of an open file into the text buffer from n on: the bytes the buffer then holds.
       read(2) answers a count, 0 at the end, below 0 on an error. *)
    fun read_loop{n:nat | n <= TEXT_BYTES} .<TEXT_BYTES-n>. (
        pf: !KernelIo | fd: Nat,
        n: int n
    ):<!wrt> natLte(TEXT_BYTES) =
        if n >= TEXT_BYTES then
            n
        else let
            val got = k_read_text(fd, n, TEXT_BYTES - n)
        in
            if got <= 0 then
                n
            else if got <= TEXT_BYTES - n then
                read_loop(pf | fd, n + got)
            else
                n
        end

    (* Reads the file named by the path buffer into the text buffer: the byte
       count, or None for a file that cannot be opened (the error stays here). *)
    fn read_path(pf: !KernelIo | (*none*) ):<!wrt> maybe_len = let
        val fd = k_open_path()
    in
        if fd < 0 then
            ~1
        else let
            val n = read_loop(pf | fd, 0)
            val () = k_close(fd)
        in
            n
        end
    end

    (* The affinity mask of the thread into set s: true when the call succeeded. *)
    fn kernel_affinity{s:nat | s < CPU_SETS}(pf: !KernelIo | s: int s):<!wrt> bool =
        k_getaffinity(s) = 0

    (* The CPU the thread runs on: ~1 when the system cannot tell, MAX_CPUS for one past the CPU
       table. *)
    fn kernel_cpu(pf: !KernelIo | (*none*) ):<!ref> [c:int | ~1 <= c; c <= MAX_CPUS] int(c) = let
        val c = int_of_llint(llint_of_any_int(k_getcpu()))
    in
        if c < 0 then
            ~1
        else if c < MAX_CPUS then
            c
        else
            MAX_CPUS
    end

    fn kernel_ticks_per_second(pf: !KernelIo | (*none*) ):<!ref> I64 = k_clk_tck()

    fn kernel_l2_bytes(pf: !KernelIo | (*none*) ):<!ref> I64 = k_l2_bytes()
end

(* ---- small helpers ---- *)
(* The one place of this file that stops the process: a call that broke the contract of the
   raw ring API (a worker, kind or chunk that does not exist, a ring without room, a result
   that is not there), or a pool size the C test driver passed above the limit. The reasons are
   the log lines. No ring lock is held here. *)
fn contract_halt_die(msg: string):<!wrt> void = k_die(msg)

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
typedef maybe_cpu = [i:int | i >= ~1; i < MAX_CPUS] int i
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
            k_yield()
        else if pick = 1LL then
            k_sleep_us(y % 400LL)
        else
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
        val () = k_yield()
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
    val () = if k_core(w) >= 0 then k_pin_self(w) else ()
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
    val w = int_of_llint(llint_of_any_int(k_worker_index(arg)))
in
    if w < 0 then
        ~1
    else if w < POOL_MAX then
        w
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

(* ---- paths and reads (main thread, before or outside the workers) ---- *)
(* The length is compared as the size_t it is before it becomes an int: an int index below
   PATH_BYTES, never a longer length cut to 32 bits. *)
fn path_add{o:nat | o < PATH_BYTES}(off: int o, s: string):<1> natLt(PATH_BYTES) = let
    val s1 = airlock_string(s)
    val len = string1_length(s1)
in
    if len < i2sz(PATH_BYTES) then let
        val n = sz2i(len)
    in
        if off + n < PATH_BYTES then let
            val () = k_path_put(off, s1)
        in
            off + n
        end else
            off
    end else
        off
end

fn path_digit{o:nat | o < PATH_BYTES}(off: int o, d: natLt(10)):<!wrt> natLt(PATH_BYTES) =
    if off + 1 < PATH_BYTES then let
        val () = k_set_path_byte(off, 48 + d)
    in
        off + 1
    end else
        off

(* The digit of n at the place 1, 10, 100 or 1000. *)
fn digit_at{n:nat}{p:pos}(n: int n, place: int p):<> natLt(10) = quotient(n, place) % 10

(* The decimal digits of a CPU number, most significant first, no leading zeros. *)
fn path_add_int{o:nat | o < PATH_BYTES}{n:nat | n < MAX_CPUS}(
    off: int o,
    n: int n
):<!wrt> natLt(PATH_BYTES) =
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

fn path_finish{o:nat | o < PATH_BYTES}(off: int o):<!wrt> void = k_set_path_byte(off, 0)

fn cpu_path(c: cpu, leaf: string):<1> void = let
    val o = path_add(0, "/sys/devices/system/cpu/cpu")
    val o = path_add_int(o, c)
    val o = path_add(o, "/")
in
    path_finish(path_add(o, leaf))
end

(* Whether the byte at i of the text is c; no byte is past its end. *)
fn text_is{n:nat | n <= TEXT_BYTES}{i:nat}(
    pf: !KernelIo | len: int n,
    i: int i,
    c: Ascii
):<!ref> bool = if i < len then kernel_byte(pf | i) = c else false

(* Whether a number starts at i. *)
fn digit_here{n:nat | n <= TEXT_BYTES}{i:nat}(pf: !KernelIo | len: int n, i: int i):<!ref> bool =
    if i < len then let
        val c = kernel_byte(pf | i)
    in
        c >= 48 andalso c <= 57
    end else
        false

(* (value, next index): decimal digits from i (none: value 0, next = i), at most 18 of them.
   place is 10 to the power of the digits read so far: the value stays below it, and a digit is
   read only while place is at most 10^17 (fewer than 18 digits read). *)
fun parse_digits
    {n:nat | n <= TEXT_BYTES}
    {i:nat | i <= n}
    {a,p:nat | a < p; p <= PARSED_LIMIT}
    .<PARSED_LIMIT-p>.
(pf: !KernelIo | len: int n, i: int i, place: llint(p), acc: llint(a)):<!ref> @(Parsed, natLte(n)) =
    if place > 100000000000000000LL then
        @(acc, i)
    else if i < len then let
        val c = kernel_byte(pf | i)
    in
        if c >= 48 then (
            if c <= 57 then
                parse_digits(pf | len, i + 1, place * 10LL, acc * 10LL + llint_of(c - 48))
            else
                @(acc, i)
        ) else
            @(acc, i)
    end else
        @(acc, i)

fn parse_number{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}(
    pf: !KernelIo | len: int n,
    i: int i
):<!ref> @(Parsed, natLte(n)) = parse_digits(pf | len, i, 1LL, 0LL)

fun skip_spaces{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k
):<!ref> natLte(n) =
    if left = 0 then
        i
    else if i < len then (
        if kernel_byte(pf | i) = 32 then
            skip_spaces(pf | len, i + 1, left - 1)
        else
            i
    ) else
        i

(* ---- CPU sets ---- *)
fn cpu_word(c: cpu):<> natLt(CPU_WORDS) = c / 64

fn cpu_bit(c: cpu):<> ullint = g0uint_lsl_ullint(g0int2uint_int_ullint(1), c % 64)

fun set_clear{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (s: setid, i: int i):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(s, i, g0int2uint_int_ullint(0))
    in
        set_clear(s, i + 1)
    end else
        ()

fn set_add(s: setid, c: cpu):<!wrt> void = let
    val i = cpu_word(c)
in
    k_set_set_word(s, i, g0uint_lor_ullint(k_set_word(s, i), cpu_bit(c)))
end

fn set_has(s: setid, c: maybe_cpu):<!wrt> bool =
    if c < 0 then
        false
    else
        g0uint_land_ullint(k_set_word(s, cpu_word(c)), cpu_bit(c)) <> g0int2uint_int_ullint(0)

(* How many of the CPUs c.. of the set s are in it, added to acc (the count so far). *)
fun set_count{c:nat | c <= MAX_CPUS}{a:nat | a <= c} .<MAX_CPUS-c>. (
    s: setid,
    c: int c,
    acc: int a
):<!wrt> natLte(MAX_CPUS) =
    if c < MAX_CPUS then (
        if set_has(s, c) then
            set_count(s, c + 1, acc + 1)
        else
            set_count(s, c + 1, acc)
    ) else
        acc

fun set_first{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (s: setid, c: int c):<!wrt> maybe_cpu =
    if c < MAX_CPUS then
        (if set_has(s, c) then c else set_first(s, c + 1))
    else
        ~1

fun set_copy{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (
    dst: setid,
    src: setid,
    i: int i
):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, k_set_word(src, i))
    in
        set_copy(dst, src, i + 1)
    end else
        ()

fun set_and{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (dst: setid, src: setid, i: int i):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, g0uint_land_ullint(k_set_word(dst, i), k_set_word(src, i)))
    in
        set_and(dst, src, i + 1)
    end else
        ()

fun set_or{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (dst: setid, src: setid, i: int i):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, g0uint_lor_ullint(k_set_word(dst, i), k_set_word(src, i)))
    in
        set_or(dst, src, i + 1)
    end else
        ()

fun set_to_worker{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (
    w: wid,
    src: setid,
    i: int i
):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_cpu_word(w, i, k_set_word(src, i))
    in
        set_to_worker(w, src, i + 1)
    end else
        ()

fn worker_has_cpu(w: wid, c: cpu):<!ref> bool =
    g0uint_land_ullint(k_cpu_word(w, cpu_word(c)), cpu_bit(c)) <> g0int2uint_int_ullint(0)

fun worker_first_cpu{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (w: wid, c: int c):<!ref> maybe_cpu =
    if c < MAX_CPUS then (
        if worker_has_cpu(w, c) then
            c
        else
            worker_first_cpu(w, c + 1)
    ) else
        ~1

(* A parsed CPU number as a CPU, ~1 past the CPU table. *)
fn clamp_cpu{v:nat | v < PARSED_LIMIT + 4096}(v: llint(v)):<> maybe_cpu =
    if v < 1024LL then int_of_llint(v) else ~1

(* left: CPUs that can still be added; clamp_cpu stops the walk at MAX_CPUS anyway. *)
fun add_range_left{k:nat}{a,b:nat | a <= PARSED_LIMIT + 4096; b < PARSED_LIMIT + 4096} .<k>. (
    left: int k,
    s: setid,
    a: llint(a),
    b: llint(b)
):<!wrt> void =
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
            add_range_left(left - 1, s, a + 1LL, b)
        end else
            ()
    end

fn add_range(s: setid, a: Parsed, b: RangeEnd):<!wrt> void = add_range_left(MAX_CPUS, s, a, b)

fn range_end{n:nat | n <= TEXT_BYTES}{j:nat | j <= n}(
    pf: !KernelIo | len: int n,
    j: int j,
    a: Parsed
):<!ref> @(Parsed, natLte(n)) =
    if j < len then (
        if kernel_byte(pf | j) = 45 then
            parse_number(pf | len, j + 1)
        else
            @(a, j)
    ) else
        @(a, j)

(* "0-5,12-17\n" into set s; the list is bounded by the text length. *)
fun parse_list{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | s: setid,
    len: int n,
    i: int i,
    left: int k
):<!ref,!wrt> void =
    if left = 0 then
        ()
    else if not(digit_here(pf | len, i)) then
        ()
    else let
        val @(a, j) = parse_number(pf | len, i)
        val @(b, j) = range_end(pf | len, j, a)
        val () = add_range(s, a, if b - a > 4096LL then a + 4096LL else b)
    in
        if j < len then (
            if kernel_byte(pf | j) = 44 then
                parse_list(pf | s, len, j + 1, left - 1)
            else
                ()
        ) else
            ()
    end

fn read_cpu_list(pf: !KernelIo | s: setid):<!ref,!wrt> bool = let
    val () = set_clear(s, 0)
    val len = read_path(pf | )
in
    if len >= 0 then let
        val () = parse_list(pf | s, len, 0, len)
    in
        true
    end else
        false
end

fn cpu_list(pf: !KernelIo | c: cpu, leaf: string, s: setid):<1> bool = let
    val () = cpu_path(c, leaf)
in
    read_cpu_list(pf | s)
end

(* ---- topology ---- *)
(* The unit a cache size is written in: "K" or "k", "M" or "m", anything else plain bytes. *)
datatype SizeUnit =
    | UnitByte of ()
    | UnitKiB of ()
    | UnitMiB of ()

fn size_unit{n:nat | n <= TEXT_BYTES}{i:nat}(pf: !KernelIo | len: int n, i: int i):<!ref> SizeUnit =
    if text_is(pf | len, i, 75) orelse text_is(pf | len, i, 107) then
        UnitKiB()
    else if text_is(pf | len, i, 77) orelse text_is(pf | len, i, 109) then
        UnitMiB()
    else
        UnitByte()

(* v units of unit bytes, held at L2_BYTES_CAP (clamp, see L2Bytes): units of 1, 1 KiB or 1 MiB. *)
fn l2_scaled{v:nat | v < PARSED_LIMIT}(
    v: llint(v),
    unit: SizeUnit
):<> [b:nat | b <= L2_BYTES_CAP] llint(b) =
    case+ unit of
    | UnitKiB() =>
        if v > 1099511627776LL then
            L2_BYTES_CAP_VALUE
        else
            v * 1024LL
    | UnitMiB() =>
        if v > 1073741824LL then
            L2_BYTES_CAP_VALUE
        else
            v * 1048576LL
    | UnitByte() =>
        if v > L2_BYTES_CAP_VALUE then
            L2_BYTES_CAP_VALUE
        else
            v

fn l2_size_bytes(pf: !KernelIo | c: cpu):<1> [b:nat | b <= L2_BYTES_CAP] llint(b) = let
    val () = cpu_path(c, "cache/index2/size")
    val len = read_path(pf | )
in
    if len < 0 then
        0LL
    else let
        val @(v, j) = parse_number(pf | len, 0)
    in
        l2_scaled(v, size_unit(pf | len, j))
    end
end

(* How many CPUs the sysfs list `leaf` of CPU c names: 1 when the file cannot be read. *)
fn cpus_listed(pf: !KernelIo | c: cpu, leaf: string):<1> natLte(MAX_CPUS) =
    if cpu_list(pf | c, leaf, SET_TMP) then
        set_count(SET_TMP, 0, 0)
    else
        1

(* The CPUs of an L2 per thread of a core: how many cores share it. *)
fn shared_by(sharers: natLte(MAX_CPUS), threads: natLte(MAX_CPUS)):<> natLte(MAX_CPUS) =
    if threads >= 1 then
        quotient(sharers, threads)
    else
        sharers

(* The bytes of CPU c's L2: what sysfs names, else sysconf's answer, else DEFAULT_L2_BYTES. *)
fn l2_bytes(pf: !KernelIo | c: cpu):<1> L2Bytes = let
    val sized = l2_size_bytes(pf | c)
in
    if sized > 0LL then
        sized
    else let
        val v = kernel_l2_bytes(pf | )
    in
        if v > L2_BYTES_CAP_VALUE then
            L2_BYTES_CAP_VALUE
        else if v > 0LL then
            v
        else
            llint_of(DEFAULT_L2_BYTES)
    end
end

fn at_least_one(n: natLte(MAX_CPUS)):<> [m:pos | m <= MAX_CPUS] int(m) = if n >= 1 then n else 1

(* A natural llint over a positive one: natural and at most the dividend (quotient_le). *)
fn lquotient{x:nat}{y:pos}(x: llint(x), y: llint(y)):<> [q:nat | q <= x] llint(q) = let
    prval () = quotient_le{x,y}()
in
    x / y
end

(* Bytes of L2 per worker sharing it (Intel E-core clusters share one L2). *)
fn l2_share(pf: !KernelIo | c: cpu):<1> natLte(CHUNK_SHARE_MAX) = let
    val bytes = l2_bytes(pf | c)
    val sharers = cpus_listed(pf | c, "cache/index2/shared_cpu_list")
    (* SMT siblings share the core's L2 but only one of them runs a worker. *)
    val threads = cpus_listed(pf | c, "topology/thread_siblings_list")
    val on_l2 = shared_by(sharers, threads)
    val share = lquotient(bytes, llint_of(at_least_one(on_l2)))
in
    if share < llint_of(CHUNK_SHARE_MAX) then
        int_of_llint(share)
    else
        CHUNK_SHARE_MAX
end

fun copy_cgroup{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{o:nat | o < PATH_BYTES}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    off: int o,
    left: int k
):<!ref,!wrt> natLt(PATH_BYTES) =
    if left = 0 then
        off
    else if i < len then let
        val c = kernel_byte(pf | i)
    in
        if c = 0 orelse c = 10 then
            off
        else if off + 1 < PATH_BYTES then let
            val () = k_set_path_byte(off, c)
        in
            copy_cgroup(pf | len, i + 1, off + 1, left - 1)
        end else
            off
    end else
        off

(* quota over period, rounded up, held at MAX_CPUS. *)
fn quota_cpus{q:nat | q < PARSED_LIMIT}{p:pos | p < PARSED_LIMIT}(
    q: llint(q),
    period: llint(p)
):<> natLte(MAX_CPUS) = let
    val cpus = lquotient(q + period - 1LL, period)
in
    if cpus > 1024LL then
        MAX_CPUS
    else
        int_of_llint(cpus)
end

(* What the cgroup file held: a quota, none, or something that is neither. The pool starts under a
   lock, and nothing is logged under a lock: the answer goes out with pool_start (quota_log). *)
datatype QuotaAnswer =
    | QuotaRead of ()
    | QuotaMalformed of ()

fn quota_log(answer: QuotaAnswer):<1> void =
    case+ answer of
    | QuotaRead() => ()
    | QuotaMalformed() =>
        println!("event=cgroup_quota status=rejected reason=malformed fallback=no_limit")

(* CPUs the cgroup quota allows (cgroup v2 cpu.max "quota period"), or 0 = no limit. A quota
   above the CPU table is read as MAX_CPUS: no pool of at most POOL_MAX workers sees a difference
   (quota_cores). A file that names neither "max" nor a positive quota and period is no limit,
   rejected visibly. *)
fn cpu_quota(pf: !KernelIo | (*none*) ):<1> @(natLte(MAX_CPUS), QuotaAnswer) = let
    val qlen = read_path(pf | )
in
    if qlen < 0 then
        @(0, QuotaRead())
    else if text_is(pf | qlen, 0, 109) then
        @(0, QuotaRead())
    else let
        val @(q, j) = parse_number(pf | qlen, 0)
        val @(period, _) = parse_number(pf | qlen, skip_spaces(pf | qlen, j, 8))
    in
        if q > 0LL then (
            if period > 0LL then
                @(quota_cpus(q, period), QuotaRead())
            else
                @(0, QuotaMalformed())
        ) else
            @(0, QuotaMalformed())
    end
end

(* The one place the cgroup quota enters the pool. *)
fn cgroup_cpus(pf: !KernelIo | (*none*) ):<1> @(natLte(MAX_CPUS), QuotaAnswer) = let
    val () = path_finish(path_add(0, "/proc/self/cgroup"))
    val len = read_path(pf | )
in
    if len < 3 then
        @(0, QuotaRead())
    else if text_is(pf | len, 0, 48)
        andalso text_is(pf | len, 1, 58)
        andalso text_is(pf | len, 2, 58)
    then let
        val o = path_add(0, "/sys/fs/cgroup")
        val o = copy_cgroup(pf | len, 3, o, len)
        val () = path_finish(path_add(o, "/cpu.max"))
    in
        cpu_quota(pf | )
    end else
        @(0, QuotaRead())
end

(* Which cores a scan visits: those in the main thread's L3 domain first, then the rest. *)
datatype ScanPass =
    | MainL3Cores of ()
    | OtherCores of ()

(* Physical cores in the affinity mask except the main thread's, cores in the
   main thread's L3 domain first; core n's CPUs go to worker n. *)
fun scan_cores{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (
    pf: !KernelIo | c: int c,
    pass: ScanPass,
    self: maybe_cpu,
    n: natLte(POOL_MAX)
):<1> natLte(POOL_MAX) =
    if c >= MAX_CPUS then
        n
    else if n >= POOL_MAX then
        n
    else if not(set_has(SET_ALLOWED, c)) orelse set_has(SET_SEEN, c) then
        scan_cores(pf | c + 1, pass, self, n)
    else if (
        case+ pass of
          MainL3Cores() => not(set_has(SET_MAIN_L3, c))
        | OtherCores() => set_has(SET_MAIN_L3, c)
    )
    then
        scan_cores(pf | c + 1, pass, self, n)
    else let
        val () =
            if cpu_list(pf | c, "topology/thread_siblings_list", SET_SIBLINGS) then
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
            scan_cores(pf | c + 1, pass, self, n)
        else let
            val () = set_to_worker(n, SET_SIBLINGS, 0)
        in
            scan_cores(pf | c + 1, pass, self, n + 1)
        end
    end

(* The CPU the main thread runs on: what the system answered, else the first allowed CPU. *)
fn main_cpu(pf: !KernelIo | (*none*) ):<!ref,!wrt> maybe_cpu = let
    val got = kernel_cpu(pf | )
in
    if got < 0 then
        set_first(SET_ALLOWED, 0)
    else if got < MAX_CPUS then
        got
    else
        ~1
end

fn list_cores(pf: !KernelIo | (*none*) ):<1> natLte(POOL_MAX) = let
    val () = set_clear(SET_ALLOWED, 0)
    (* A failed call leaves the set empty: no free core, so no worker. *)
    val () =
        if kernel_affinity(pf | SET_ALLOWED) then
            ()
        else
            set_clear(SET_ALLOWED, 0)
    val () = set_clear(SET_SEEN, 0)
    val self = main_cpu(pf | )
    val () =
        if self < 0 then
            set_copy(SET_MAIN_L3, SET_ALLOWED, 0)
        else if cpu_list(pf | self, "cache/index3/shared_cpu_list", SET_MAIN_L3) then
            ()
        else
            set_copy(SET_MAIN_L3, SET_ALLOWED, 0)
    val n = scan_cores(pf | 0, MainL3Cores(), self, 0)
in
    scan_cores(pf | 0, OtherCores(), self, n)
end

(* The CPU a worker's cache share is measured on: its own, else CPU 0. *)
fn cpu_or_first(core: maybe_cpu):<> cpu = if core >= 0 then core else 0

fn worker_core(w: wid, cores: natLte(POOL_MAX)):<!ref> maybe_cpu =
    if w < cores then worker_first_cpu(w, 0) else ~1

fun setup_worker{i,n:nat | i <= n; n <= POOL_MAX} .<n-i>. (
    pf: !KernelIo | i: int i,
    wanted: int n,
    cores: natLte(POOL_MAX)
):<1> void =
    if i < wanted then let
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
        val () = k_set_chunk(i, quotient(l2_share(pf | c), 2))
        val () = k_set_context(i, the_null_ptr)
    in
        setup_worker(pf | i + 1, wanted, cores)
    end else
        ()

fun start_workers{i,n:nat | i <= n; n <= POOL_MAX} .<n-i>. (
    i: int i,
    wanted: int n
):<!wrt> natLte(n) =
    if i >= wanted then
        i
    else if k_thread_start(i) = 0 then let
        val () = k_thread_clock(i)
    in
        start_workers(i + 1, wanted)
    end else
        i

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

(* Nanoseconds per tick of /proc/stat: 10^9 over sysconf's ticks per second, 10^7 when it does not
   answer. *)
fn tick_ns(ticks: I64):<> RegTick =
    if ticks > 0LL then
        lquotient(1000000000LL, ticks)
    else
        10000000LL

(* Starts the workers, under the lock of the pool's start; the answer is for quota_log. *)
fn pool_start(lock: !PoolStartHeld | (*none*) ):<1> QuotaAnswer = let
    prval pf = KernelIoOpen()
    val cores = list_cores(pf | )
    val () = set_reg_pool(REG_HOST_CORES, cores)
    val @(quota, answer) = cgroup_cpus(pf | )
    val n = quota_cores(cores, quota)
    val wanted = wanted_workers(n, int_of_llint(k_reg_forced(REG_FORCED)))
    val () = k_set_reg_tick(REG_TICK_NS, tick_ns(kernel_ticks_per_second(pf | )))
    val () =
        if wanted < 1 then
            ()
        else let
            val () = set_reg_pool(REG_SLOTS, wanted)
        in
            setup_worker(pf | 0, wanted, cores)
        end
    prval () = kernel_io_close(pf)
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
    answer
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
fn flat_size{n:int}(n: int(n)):<!wrt> [r:nat |
    r <= 32;
    (n < 0 && r == 0) || (0 <= n && n <= 32 && r == n) || n > 32
] int(r) =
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

implement workers_configure_flat(size, jitter, counters, wrap, search) =
    workers_configure(@{
        size_auto = size < 0,
        size = flat_size(int_of_llint(llint_of_any_int(size))),
        jitter = jitter <> 0,
        counters = counters <> 0,
        wrap = wrap <> 0,
        search = search <> 0
    })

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

(* ---- availability (main thread) ---- *)
fun clear_sample{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (c: int c):<!wrt> void =
    if c < MAX_CPUS then let
        val () = k_set_cpu_busy(SAMPLE_NOW, c, 0LL)
        val () = k_set_cpu_total(SAMPLE_NOW, c, 0LL)
    in
        clear_sample(c + 1)
    end else
        ()

fun keep_sample{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (c: int c):<!ref,!wrt> void =
    if c < MAX_CPUS then let
        val () = k_set_cpu_busy(SAMPLE_PREV, c, k_cpu_busy(SAMPLE_NOW, c))
        val () = k_set_cpu_total(SAMPLE_PREV, c, k_cpu_total(SAMPLE_NOW, c))
    in
        keep_sample(c + 1)
    end else
        ()

(* The part of tick field f that counts as busy: all of it but idle (3) and iowait (4). *)
fn busy_part(field: natLt(8), v: Parsed):<> Parsed =
    if field <> 3 andalso field <> 4 then v else 0LL

(* Eight tick fields after "cpuN": user nice system idle iowait irq softirq steal. `field` is
   how many are read, so field + left stays 8; each field is below PARSED_LIMIT, so the sums of
   the f fields read stay below f * PARSED_LIMIT. *)
fun parse_ticks
    {n:nat | n <= TEXT_BYTES}
    {i:nat | i <= n}
    {k:nat}
    {f:nat | f + k <= 8}
    {b,t:nat | b <= f * PARSED_LIMIT; t <= f * PARSED_LIMIT}
    .<k>.
(
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k,
    busy: llint(b),
    total: llint(t),
    field: int f
):<!ref> [g:nat | g <= 8] [c,u:nat | c <= g * PARSED_LIMIT; u <= g * PARSED_LIMIT] @(
    int(g),
    llint(c),
    llint(u),
    natLte(n)
) =
    if left = 0 then
        @(field, busy, total, i)
    else let
        val j = skip_spaces(pf | len, i, 64)
    in
        if not(digit_here(pf | len, j)) then
            @(field, busy, total, j)
        else let
            val @(v, next) = parse_number(pf | len, j)
        in
            parse_ticks(pf | len, next, left - 1, busy + busy_part(field, v), total + v, field + 1)
        end
    end

fun skip_line{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k
):<!ref> natLte(n) =
    if left = 0 then
        i
    else if i >= len then
        i
    else if kernel_byte(pf | i) = 10 then
        i + 1
    else
        skip_line(pf | len, i + 1, left - 1)

(* The ticks of the "cpuN" row whose number starts at j; a tick sum is held at COUNT64_MAX
   (clamp: count64_of, 2^54 ticks are not reached). *)
fn read_cpu_row{n:nat | n <= TEXT_BYTES}{j:nat | j <= n}(
    pf: !KernelIo | len: int n,
    j: int j
):<!ref,!wrt> void = let
    val @(id, j) = parse_number(pf | len, j)
    val @(fields, busy, total, _) = parse_ticks(pf | len, j, 8, 0LL, 0LL, 0)
    val c = clamp_cpu(id)
in
    if fields <> 8 then
        ()
    else if c >= 0 then let
        val () = k_set_cpu_busy(SAMPLE_NOW, c, count64_of(busy))
    in
        k_set_cpu_total(SAMPLE_NOW, c, count64_of(total))
    end else
        ()
end

fun parse_stat{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k
):<!ref,!wrt> void =
    if left = 0 then
        ()
    else if i >= len then
        ()
    else let
        val () =
            if i + 3 < len then (
                if text_is(pf | len, i, 99)
                    andalso text_is(pf | len, i + 1, 112)
                    andalso text_is(pf | len, i + 2, 117)
                    andalso digit_here(pf | len, i + 3)
                then
                    read_cpu_row(pf | len, i + 3)
                else
                    ()
            ) else
                ()
    in
        parse_stat(pf | len, skip_line(pf | len, i, len), left - 1)
    end

fn read_proc_stat(pf: !KernelIo | (*none*) ):<1> bool = let
    val () = clear_sample(0)
    val () = path_finish(path_add(0, "/proc/stat"))
    val len = read_path(pf | )
in
    if len >= 0 then let
        val () = parse_stat(pf | len, 0, len)
    in
        true
    end else
        false
end

(* acc + d, held at TICK_SUM_CAP either way (clamp, see TickSum). *)
fn tick_sum{d:int | ~COUNT64_MAX <= d; d <= COUNT64_MAX}(acc: TickSum, d: llint(d)):<> TickSum = let
    val v = acc + d
in
    if v > TICK_SUM_CAP_VALUE then
        TICK_SUM_CAP_VALUE
    else if v < 0LL - TICK_SUM_CAP_VALUE then
        0LL - TICK_SUM_CAP_VALUE
    else
        v
end

fun core_ticks{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (
    w: wid,
    c: int c,
    busy: TickSum,
    span: TickSum
):<!ref> @(TickSum, TickSum) =
    if c < MAX_CPUS then (
        if worker_has_cpu(w, c) then
            core_ticks(
                w,
                c + 1,
                tick_sum(busy, k_cpu_busy(SAMPLE_NOW, c) - k_cpu_busy(SAMPLE_PREV, c)),
                tick_sum(span, k_cpu_total(SAMPLE_NOW, c) - k_cpu_total(SAMPLE_PREV, c))
            )
        else
            core_ticks(w, c + 1, busy, span)
    ) else
        @(busy, span)

(* Whether the busy time of a worker's CPUs between the two samples can be read. *)
datatype CoreSample =
    | CoreMeasured of ()
    | CoreUnmeasured of ()

fn measure_core(w: wid, sample: CoreSample):<!ref> @(TickSum, TickSum) =
    case+ sample of
    | CoreMeasured() => core_ticks(w, 0, 0LL, 0LL)
    | CoreUnmeasured() => @(0LL, 0LL)

(* ticks * tick nanoseconds, for a tick sum and a tick length within their caps: at most
   TICK_SUM_CAP * TICK_NS_MAX either way (the product lemma of foundation/arith.sats). *)
fn tick_ns_of{a,b:int | ~TICK_SUM_CAP <= a; a <= TICK_SUM_CAP; 0 <= b; b <= TICK_NS_MAX}(
    ticks: llint(a),
    tick: llint(b)
):<> [c:int | ~(TICK_SUM_CAP * TICK_NS_MAX) <= c; c <= TICK_SUM_CAP * TICK_NS_MAX] llint(c) = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_bound_lemma{TICK_SUM_CAP,TICK_NS_MAX}(pf)
in
    ticks * tick
end

(* A core is free for us when other programs used less than half of it since
   the last sample; our own worker's time on that core does not count. *)
fun judge_workers{i:nat | i <= POOL_MAX}{a:nat | a <= i} .<POOL_MAX-i>. (
    i: int i,
    n: natLte(POOL_MAX),
    ok: bool,
    sampled: Instant,
    active: int a
):<!ref,!wrt> natLte(POOL_MAX) =
    if i < n then let
        (* A worker's CPU time is held at COUNT64_MAX (clamp: count64_of, 208 days of it). *)
        val mine = count64_of(k_thread_cpu_ns(i))
        val tick = k_reg_tick(REG_TICK_NS)
        val measured = ok andalso sampled <> 0LL andalso k_core(i) >= 0
        val @(busy, span) = measure_core(
            i,
            if measured then
                CoreMeasured()
            else
                CoreUnmeasured()
        )
        val foreign = tick_ns_of(busy, tick) - (mine - k_cpu_ns_seen(i))
        val free = span <= 0LL orelse foreign * 2LL < tick_ns_of(span, tick)
        val () = k_set_active(i, if free then 1 else 0)
        val () = k_set_cpu_ns_seen(i, mine)
    in
        if free then
            judge_workers(i + 1, n, ok, sampled, active + 1)
        else
            judge_workers(i + 1, n, ok, sampled, active)
    end else
        active

fn refresh_load():<1> void = let
    val now = kernel_clock_now()
    val sampled = k_reg_sampled(REG_LOAD_SAMPLED_AT)
in
    if sampled <> 0LL andalso now - sampled < LOAD_SAMPLE_NS then
        ()
    else let
        prval pf = KernelIoOpen()
        val ok = read_proc_stat(pf | )
        prval () = kernel_io_close(pf)
        val n = pool_count()
        val active = judge_workers(0, n, ok, sampled, 0)
        val active: natLte(POOL_MAX) =
            if active = 0 andalso n > 0 then let
                val () = k_set_active(0, 1)
            in
                1
            end else
                active
        val () = set_reg_pool(REG_ACTIVE_COUNT, active)
        val () = keep_sample(0)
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
implement workers_submit(worker, kind, job) = let
    val w = started_worker(worker)
in
    if w < 0 then
        contract_halt_die("submit target")
    else if ring_push(w, RING_JOBS, kind, job) then
        k_ring_wake(w)
    else
        contract_halt_die("submit without room")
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

implement workers_take(worker, kind) = let
    val w = started_worker(worker)
    val entry = (
        if w >= 0 then
            ring_take(w, result_ring(kind))
        else
            no_entry()
    ): RingEntry
    val () =
        if entry.0 then
            ()
        else
            contract_halt_die(
                if w < 0 then
                    "take target"
                else
                    "take without result"
            )
in
    entry.2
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

implement search_park_raw(chunk, result) = let
    val [i:int] c = planned_chunk(chunk)
    val free = (
        if c >= 0 then
            (if ptr_is_null(k_parked(c)) then true else false)
        else
            false
    ): [b:bool | ~b || i >= 0] bool(b)
in
    if free then
        k_set_parked(c, result)
    else
        contract_halt_die(
            if c < 0 then
                "search park slot"
            else
                "search park slot taken"
        )
end

implement search_unpark_raw(chunk) = let
    val [i:int] c = planned_chunk(chunk)
    (* The parked result, read once; a slot that does not exist reads as empty. *)
    val p = (if c >= 0 then k_parked(c) else the_null_ptr): ptr
    val full = (
        if c >= 0 then
            (if ptr_isnot_null(p) then true else false)
        else
            false
    ): [b:bool | ~b || i >= 0] bool(b)
in
    if full then let
        val () = k_set_parked(c, the_null_ptr)
    in
        p
    end else let
        val () = contract_halt_die(
            if c < 0 then
                "search unpark slot"
            else
                "search unpark empty slot"
        )
    in
        the_null_ptr
    end
end

implement search_sent() = reg_bump(REG_SEARCH_INFLIGHT, RegUp())

implement search_got() = reg_bump(REG_SEARCH_INFLIGHT, RegDown())

implement search_inflight() = reg_tally(REG_SEARCH_INFLIGHT)

implement search_parallel_enabled() = not(reg_flag(REG_SEARCH_OFF)) andalso workers_ensure() > 0
