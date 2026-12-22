#ifndef ANTH_KERNEL_CATS
#define ANTH_KERNEL_CATS
/* The single C adaptor of the release runtime kernel (docs/skill.md, "Dürüst
 * Sınırlar"). It holds nothing but:
 *   - storage declarations of the process-wide root cells (statics), and
 *   - one-line, loop-free, branch-free accessors: a plain root cell, a mutex or
 *     condition, a thread-local cell, a relaxed counter, and syscalls.
 * What several threads share is plain and reached under its own mutex. The
 * atomics left count or hand out numbers (statistics, a row, a heap, a segment,
 * a build number) and are all relaxed: none of them orders or publishes data.
 * Every decision (indexing, bounds, summing, protocols) is ATS2 code in
 * src/core_runtime/kernel/*.dats; the ATS declarations of these macros carry
 * the static bounds, so a macro is only ever reached with a proven index. */
#include <stdatomic.h>
#include <stdalign.h>
#include <stddef.h>
#include <stdint.h>
#include <time.h>
#include <string.h>
#include "core_runtime/performance_ids.h"

/* The cache line every per-thread structure and every lock is laid out on, in bytes. The build sets
 * it, the same for every C unit (cmake/CacheLine.cmake): two units that disagreed on it would
 * disagree on where these cells lie, so there is no default here. */
#ifndef ANTH_CACHE_LINE
#error "ANTH_CACHE_LINE is not defined: build with CMake (cmake/CacheLine.cmake)"
#endif
_Static_assert(ANTH_CACHE_LINE == 64 || ANTH_CACHE_LINE == 128 || ANTH_CACHE_LINE == 256, "a cache line of 64, 128 or 256 bytes");

/* ---- per-thread statistics rows (thread_stats.dats) ---- */
#define ANTH_STATS_SLOTS 128
#define ANTH_STATS_WORDS 40
#define ANTH_PHASE_SLOTS 64
_Static_assert(PERF_COUNTER_COUNT <= 29, "counters end before live, allocs, frees (words 29-31)");
_Static_assert(ANTH_STATS_WORDS == 40 && 32 * sizeof(int64_t) % ANTH_CACHE_LINE == 0, "word 32 (remote frees) starts the row's last line, alone");
_Static_assert(PERF_PHASE_COUNT <= ANTH_PHASE_SLOTS, "phase table holds every phase");
typedef struct { alignas(ANTH_CACHE_LINE) _Atomic int64_t word[ANTH_STATS_WORDS]; } AnthStatsRow;
_Static_assert(sizeof(AnthStatsRow) % ANTH_CACHE_LINE == 0, "a stats row fills whole cache lines");
extern AnthStatsRow anth_root_stats[ANTH_STATS_SLOTS];
extern alignas(ANTH_CACHE_LINE) _Atomic int anth_root_stats_claimed;
extern alignas(ANTH_CACHE_LINE) _Atomic int anth_root_main_claimed;
/* Read at every counted event and every ATS allocation, so alone on its line. */
typedef struct { alignas(ANTH_CACHE_LINE) _Atomic int enabled; } AnthPerfLine;
_Static_assert(sizeof(AnthPerfLine) == ANTH_CACHE_LINE, "the counting switch fills one cache line");
extern AnthPerfLine anth_root_perf;
extern volatile int anth_root_sample_tag;
/* Main-thread phase timers: [0] total ns, [1] calls, [2] max ns. */
extern uint64_t anth_root_phase[3][ANTH_PHASE_SLOTS];
extern _Thread_local int anth_tls_stats_slot; /* slot + 1, 0 = none yet */
extern _Thread_local int anth_tls_is_main;    /* 0 unknown, 1 main, 2 other */

#define ANTH_KERNEL_STATS_ROOTS() \
  AnthStatsRow anth_root_stats[ANTH_STATS_SLOTS]; alignas(ANTH_CACHE_LINE) _Atomic int anth_root_stats_claimed; \
  alignas(ANTH_CACHE_LINE) _Atomic int anth_root_main_claimed; AnthPerfLine anth_root_perf; \
  volatile int anth_root_sample_tag; uint64_t anth_root_phase[3][ANTH_PHASE_SLOTS]; \
  _Thread_local int anth_tls_stats_slot; _Thread_local int anth_tls_is_main;

static inline long anth_k_stats_load(int s, int k) { return atomic_load_explicit(&anth_root_stats[(s)].word[(k)], memory_order_relaxed); }
static inline void anth_k_stats_store(int s, int k, long v) { atomic_store_explicit(&anth_root_stats[(s)].word[(k)], (int64_t)(v), memory_order_relaxed); }
static inline void anth_k_stats_fetch_add(int s, int k, long v) { ((void)atomic_fetch_add_explicit(&anth_root_stats[(s)].word[(k)], (int64_t)(v), memory_order_relaxed)); }
static inline int anth_k_stats_claim(void) { return atomic_fetch_add_explicit(&anth_root_stats_claimed, 1, memory_order_relaxed); }
static inline int anth_k_stats_claimed(void) { return atomic_load_explicit(&anth_root_stats_claimed, memory_order_relaxed); }
static inline int anth_k_main_claim(void) { return (atomic_exchange_explicit(&anth_root_main_claimed, 1, memory_order_relaxed) == 0); }
static inline int anth_k_perf_enabled(void) { return atomic_load_explicit(&anth_root_perf.enabled, memory_order_relaxed); }
static inline void anth_k_perf_set_enabled(int v) { atomic_store_explicit(&anth_root_perf.enabled, (v), memory_order_relaxed); }
static inline void anth_k_sample_tag_set(int v) { ((void)(anth_root_sample_tag = (v))); }
#define anth_k_sample_tag() (anth_root_sample_tag)
static inline long anth_k_phase_load(int t, int p) { return (anth_root_phase[(t)][(p)]); }
static inline void anth_k_phase_store(int t, int p, long v) { ((void)(anth_root_phase[(t)][(p)] = (uint64_t)(v))); }
static inline int anth_k_tls_stats_slot(void) { return (anth_tls_stats_slot); }
static inline void anth_k_tls_stats_set_slot(int v) { ((void)(anth_tls_stats_slot = (v))); }
static inline int anth_k_tls_is_main(void) { return (anth_tls_is_main); }
static inline void anth_k_tls_set_is_main(int v) { ((void)(anth_tls_is_main = (v))); }

/* ---- syscalls ---- */
static inline long anth_k_clock_ns(void) { return __extension__({ struct timespec anth_k_ts; clock_gettime(CLOCK_MONOTONIC, &anth_k_ts); (long)anth_k_ts.tv_sec * 1000000000L + (long)anth_k_ts.tv_nsec; }); }

/* ---- worker pool: typed payload transfer (any module) ---- */
void anth_workers_submit(int worker, int kind, void *job);
void *anth_workers_take(int worker, int kind);
void anth_search_park(int chunk, void *result);
void *anth_search_unpark(int chunk);
/* An ATS box (job / result) is a pointer; ownership moves with it. */
static inline void anth_k_submit_box(int w, int k, void *x) { anth_workers_submit((w), (k), (void *)(x)); }
static inline void * anth_k_take_box(int w, int k) { return anth_workers_take((w), (k)); }
static inline void anth_k_park_box(int c, void *x) { anth_search_park((c), (void *)(x)); }
static inline void * anth_k_unpark_box(int c) { return anth_search_unpark((c)); }

/* ---- SIGPROF sampler: developer tool, only with -DANTHRACITE_PROFILER=ON ---- */
#ifdef ANTHRACITE_PROFILER
void anth_perf_runtime_init(void);
#else
static inline void anth_perf_runtime_init(void) { ((void)0); }
#endif
#endif /* ANTH_KERNEL_CATS */

/* ---- worker pool storage and syscalls (workers.dats only, _GNU_SOURCE) ---- */
#if defined(ANTH_KERNEL_POOL_IMPL) && !defined(ANTH_KERNEL_POOL_CATS)
#define ANTH_KERNEL_POOL_CATS
#include <pthread.h>
#include <sched.h>
#include <fcntl.h>
#include <stdlib.h>
#include <stdio.h>
#include <unistd.h>
#include <sys/syscall.h>
#include <sys/ioctl.h>
#include <linux/perf_event.h>
#define ANTH_POOL_MAX 32
#define ANTH_RING_SLOTS 256
#define ANTH_RINGS 3            /* 0 = jobs (main -> workers); 1 + kind = results of kind */
#define ANTH_WSTATS 8           /* jobs, steals, busy ns, sleeps, cycles, instructions, cache misses */
#define ANTH_CPU_WORDS 16       /* 1024 CPUs, the layout of glibc's cpu_set_t */
#define ANTH_CPU_SETS 8         /* topology scratch sets */
#define ANTH_REGS 64            /* main-thread registers */
#define ANTH_MAIN_REGS 32       /* where the registers the running main thread writes start */
#define ANTH_SEARCH_CHUNKS 4096
#define ANTH_MAX_CPUS 1024
#define ANTH_TEXT_BYTES 262144  /* sysfs / procfs read buffer (main thread) */
#define ANTH_PATH_BYTES 1024
_Static_assert(sizeof(cpu_set_t) == ANTH_CPU_WORDS * sizeof(unsigned long long), "cpu set layout");
/* A ring's lock and the indices it protects: one line, so whoever holds the lock owns them. Every
 * cell of a ring is plain and reached only under the lock (RingHeld, workers.dats). */
typedef struct { alignas(ANTH_CACHE_LINE) pthread_mutex_t lock; uint32_t head; uint32_t tail; } AnthRingLine;
_Static_assert(sizeof(AnthRingLine) == ANTH_CACHE_LINE && alignof(AnthRingLine) == ANTH_CACHE_LINE, "a ring's lock, head and tail fill one cache line");
typedef struct { AnthRingLine line; int kind[ANTH_RING_SLOTS]; void *payload[ANTH_RING_SLOTS]; } AnthRing;
_Static_assert(offsetof(AnthRing, kind) == ANTH_CACHE_LINE, "a ring's slots start on the line after its lock");
/* Where a worker sleeps: the condition belongs to the lock of its job ring. */
typedef struct { alignas(ANTH_CACHE_LINE) pthread_cond_t cond; } AnthWakeLine;
_Static_assert(sizeof(AnthWakeLine) == ANTH_CACHE_LINE, "a worker's wake condition fills one cache line");
typedef struct {
  AnthRing ring[ANTH_RINGS];
  AnthWakeLine wake;
  alignas(ANTH_CACHE_LINE) _Atomic uint64_t stat[ANTH_WSTATS];            /* worker writes */
  alignas(ANTH_CACHE_LINE) unsigned long long cpus[ANTH_CPU_WORDS];       /* set before start, read-only after */
  int core; int chunk;
  alignas(ANTH_CACHE_LINE) int hw_fd[3]; void *context;                   /* worker-private */
  alignas(ANTH_CACHE_LINE) pthread_t thread; clockid_t clock; int64_t cpu_ns_seen; int active; /* main-private */
} AnthWorkerRoot;
_Static_assert(sizeof(AnthRing) % ANTH_CACHE_LINE == 0 && sizeof(AnthWorkerRoot) % ANTH_CACHE_LINE == 0, "pool state fills whole cache lines");
extern AnthWorkerRoot anth_root_pool[ANTH_POOL_MAX];
/* The start of the pool: the lock its starter holds until the workers run, and whether they do. */
typedef struct { alignas(ANTH_CACHE_LINE) pthread_mutex_t lock; int started; } AnthPoolStartLine;
_Static_assert(sizeof(AnthPoolStartLine) == ANTH_CACHE_LINE, "the pool start lock and its cell fill one cache line");
extern AnthPoolStartLine anth_root_pool_start;
extern alignas(ANTH_CACHE_LINE) _Atomic int anth_root_visual_build;
_Static_assert(ANTH_MAIN_REGS * sizeof(int64_t) % ANTH_CACHE_LINE == 0, "the registers the workers read share no line with the main thread's");
extern alignas(ANTH_CACHE_LINE) int64_t anth_root_reg[ANTH_REGS];
extern void *anth_root_wrap_document;
extern unsigned long long anth_root_cpuset[ANTH_CPU_SETS][ANTH_CPU_WORDS];
/* /proc/stat ticks per CPU: [0] previous sample, [1] current. */
extern int64_t anth_root_cpu_busy[2][ANTH_MAX_CPUS], anth_root_cpu_total[2][ANTH_MAX_CPUS];
extern int anth_root_search_first[ANTH_SEARCH_CHUNKS + 1];
extern void *anth_root_parked[ANTH_SEARCH_CHUNKS];
extern unsigned char anth_root_text[ANTH_TEXT_BYTES];
extern char anth_root_path[ANTH_PATH_BYTES];
/* Implemented in ATS (ext#); weak identity defaults keep executables without
   job runners linkable (the pool is then never used). */
void *anth_worker_main(void *index);
void *anth_worker_context_open(void);
void anth_worker_context_free(void *context);
void *anth_worker_run(void *context, void *job);
/* Default for executables that start the pool without the ATS job runner:
   running a job there is a build error caught at run time, never a no-op.
   The weak default itself must not be noreturn: it shares a translation unit
   with the caller, which would then drop the code after the call even when
   the strong ATS definition returns. */
static inline _Noreturn void anth_k_runtime_missing(void) {
  fputs("event=worker_run status=failed reason=no_worker_runtime\n", stderr); abort(); }

/* Every lock and condition starts from its POSIX initialiser (a range designator, a GNU extension). */
#define ANTH_KERNEL_POOL_ROOTS() \
  _Pragma("clang diagnostic push") _Pragma("clang diagnostic ignored \"-Wgnu-designator\"") \
  AnthWorkerRoot anth_root_pool[ANTH_POOL_MAX] = {[0 ... ANTH_POOL_MAX - 1] = { \
    .ring = {[0 ... ANTH_RINGS - 1] = {.line = {.lock = PTHREAD_MUTEX_INITIALIZER}}}, \
    .wake = {.cond = PTHREAD_COND_INITIALIZER}}}; \
  _Pragma("clang diagnostic pop") \
  AnthPoolStartLine anth_root_pool_start = {.lock = PTHREAD_MUTEX_INITIALIZER}; \
  alignas(ANTH_CACHE_LINE) _Atomic int anth_root_visual_build; alignas(ANTH_CACHE_LINE) int64_t anth_root_reg[ANTH_REGS]; \
  void *anth_root_wrap_document; unsigned long long anth_root_cpuset[ANTH_CPU_SETS][ANTH_CPU_WORDS]; \
  int64_t anth_root_cpu_busy[2][ANTH_MAX_CPUS], anth_root_cpu_total[2][ANTH_MAX_CPUS]; \
  int anth_root_search_first[ANTH_SEARCH_CHUNKS + 1]; void *anth_root_parked[ANTH_SEARCH_CHUNKS]; \
  unsigned char anth_root_text[ANTH_TEXT_BYTES]; char anth_root_path[ANTH_PATH_BYTES]; \
  __attribute__((weak)) void *anth_worker_context_open(void) { return NULL; } \
  __attribute__((weak)) void anth_worker_context_free(void *context) { (void)context; } \
  __attribute__((weak)) void *anth_worker_run(void *context, void *job) { \
    (void)context; (void)job; anth_k_runtime_missing(); return NULL; }

#define ANTH_R(w, r) (anth_root_pool[(w)].ring[(r)])
static inline void anth_k_ring_lock(int w, int r) { ((void)pthread_mutex_lock(&ANTH_R(w, r).line.lock)); }
static inline void anth_k_ring_unlock(int w, int r) { ((void)pthread_mutex_unlock(&ANTH_R(w, r).line.lock)); }
static inline void anth_k_ring_wait(int w) { ((void)pthread_cond_wait(&anth_root_pool[(w)].wake.cond, &ANTH_R(w, 0).line.lock)); }
static inline void anth_k_ring_wake(int w) { ((void)pthread_cond_signal(&anth_root_pool[(w)].wake.cond)); }
static inline unsigned int anth_k_ring_head(int w, int r) { return (ANTH_R(w, r).line.head); }
static inline void anth_k_ring_set_head(int w, int r, unsigned int v) { ((void)(ANTH_R(w, r).line.head = (uint32_t)(v))); }
static inline unsigned int anth_k_ring_tail(int w, int r) { return (ANTH_R(w, r).line.tail); }
static inline void anth_k_ring_set_tail(int w, int r, unsigned int v) { ((void)(ANTH_R(w, r).line.tail = (uint32_t)(v))); }
static inline int anth_k_ring_kind(int w, int r, int s) { return (ANTH_R(w, r).kind[(s)]); }
static inline void anth_k_ring_set_kind(int w, int r, int s, int v) { ((void)(ANTH_R(w, r).kind[(s)] = (v))); }
static inline void * anth_k_ring_payload(int w, int r, int s) { return (ANTH_R(w, r).payload[(s)]); }
static inline void anth_k_ring_set_payload(int w, int r, int s, void *p) { ((void)(ANTH_R(w, r).payload[(s)] = (p))); }
static inline long anth_k_wstat(int w, int f) { return ((long)atomic_load_explicit(&anth_root_pool[(w)].stat[(f)], memory_order_relaxed)); }
static inline void anth_k_wstat_store(int w, int f, long v) { atomic_store_explicit(&anth_root_pool[(w)].stat[(f)], (uint64_t)(v), memory_order_relaxed); }
static inline unsigned long long anth_k_cpu_word(int w, int i) { return (anth_root_pool[(w)].cpus[(i)]); }
static inline void anth_k_set_cpu_word(int w, int i, unsigned long long v) { ((void)(anth_root_pool[(w)].cpus[(i)] = (v))); }
static inline int anth_k_core(int w) { return (anth_root_pool[(w)].core); }
static inline void anth_k_set_core(int w, int v) { ((void)(anth_root_pool[(w)].core = (v))); }
static inline int anth_k_chunk(int w) { return (anth_root_pool[(w)].chunk); }
static inline void anth_k_set_chunk(int w, int v) { ((void)(anth_root_pool[(w)].chunk = (v))); }
static inline int anth_k_hw_fd(int w, int i) { return (anth_root_pool[(w)].hw_fd[(i)]); }
static inline void anth_k_set_hw_fd(int w, int i, int v) { ((void)(anth_root_pool[(w)].hw_fd[(i)] = (v))); }
static inline void * anth_k_context(int w) { return (anth_root_pool[(w)].context); }
static inline void anth_k_set_context(int w, void *c) { ((void)(anth_root_pool[(w)].context = (c))); }
static inline long anth_k_cpu_ns_seen(int w) { return ((long)anth_root_pool[(w)].cpu_ns_seen); }
static inline void anth_k_set_cpu_ns_seen(int w, long v) { ((void)(anth_root_pool[(w)].cpu_ns_seen = (v))); }
static inline int anth_k_active(int w) { return (anth_root_pool[(w)].active); }
static inline void anth_k_set_active(int w, int v) { ((void)(anth_root_pool[(w)].active = (v))); }
static inline void anth_k_pool_lock(void) { ((void)pthread_mutex_lock(&anth_root_pool_start.lock)); }
static inline void anth_k_pool_unlock(void) { ((void)pthread_mutex_unlock(&anth_root_pool_start.lock)); }
static inline int anth_k_pool_started(void) { return (anth_root_pool_start.started); }
static inline void anth_k_pool_set_started(int v) { ((void)(anth_root_pool_start.started = (v))); }
static inline int anth_k_visual_next_build(void) { return (atomic_fetch_add_explicit(&anth_root_visual_build, 1, memory_order_relaxed) + 1); }
static inline long anth_k_reg(int i) { return ((long)anth_root_reg[(i)]); }
static inline void anth_k_set_reg(int i, long v) { ((void)(anth_root_reg[(i)] = (int64_t)(v))); }
static inline void * anth_k_wrap_document(void) { return (anth_root_wrap_document); }
static inline void anth_k_set_wrap_document(void *p) { ((void)(anth_root_wrap_document = (void *)(p))); }
static inline unsigned long long anth_k_set_word(int s, int i) { return (anth_root_cpuset[(s)][(i)]); }
static inline void anth_k_set_set_word(int s, int i, unsigned long long v) { ((void)(anth_root_cpuset[(s)][(i)] = (v))); }
static inline long anth_k_cpu_busy(int t, int c) { return ((long)anth_root_cpu_busy[(t)][(c)]); }
static inline void anth_k_set_cpu_busy(int t, int c, long v) { ((void)(anth_root_cpu_busy[(t)][(c)] = (v))); }
static inline long anth_k_cpu_total(int t, int c) { return ((long)anth_root_cpu_total[(t)][(c)]); }
static inline void anth_k_set_cpu_total(int t, int c, long v) { ((void)(anth_root_cpu_total[(t)][(c)] = (v))); }
static inline int anth_k_search_first(int i) { return (anth_root_search_first[(i)]); }
static inline void anth_k_set_search_first(int i, int v) { ((void)(anth_root_search_first[(i)] = (v))); }
static inline void * anth_k_parked(int i) { return (anth_root_parked[(i)]); }
static inline void anth_k_set_parked(int i, void *p) { ((void)(anth_root_parked[(i)] = (void *)(p))); }
static inline int anth_k_text(int i) { return ((int)anth_root_text[(i)]); }
static inline void anth_k_set_path_byte(int i, int c) { ((void)(anth_root_path[(i)] = (char)(c))); }
static inline void anth_k_path_put(int off, const char *s) { ((void)memcpy(anth_root_path + (off), (s), strlen(s))); }

/* syscalls */
static inline int anth_k_open_path(void) { return open(anth_root_path, O_RDONLY | O_CLOEXEC); }
static inline int anth_k_read_text(int fd, int off, int n) { return ((int)read((fd), anth_root_text + (off), (size_t)(n))); }
static inline void anth_k_close(int fd) { ((void)close(fd)); }
static inline int anth_k_getaffinity(int s) { return sched_getaffinity(0, sizeof(cpu_set_t), (cpu_set_t *)anth_root_cpuset[(s)]); }
static inline int anth_k_getcpu(void) { return sched_getcpu(); }
static inline long anth_k_clk_tck(void) { return ((long)sysconf(_SC_CLK_TCK)); }
static inline long anth_k_l2_bytes(void) { return ((long)sysconf(_SC_LEVEL2_CACHE_SIZE)); }
static inline int anth_k_thread_start(int w) { return pthread_create(&anth_root_pool[(w)].thread, NULL, anth_worker_main, (void *)(intptr_t)(w)); }
static inline void anth_k_thread_clock(int w) { ((void)pthread_getcpuclockid(anth_root_pool[(w)].thread, &anth_root_pool[(w)].clock)); }
static inline long anth_k_thread_cpu_ns(int w) { return __extension__({ struct timespec anth_k_ts = {0, 0}; clock_gettime(anth_root_pool[(w)].clock, &anth_k_ts); (long)anth_k_ts.tv_sec * 1000000000L + (long)anth_k_ts.tv_nsec; }); }
static inline void anth_k_pin_self(int w) { ((void)pthread_setaffinity_np(pthread_self(), sizeof(cpu_set_t), (cpu_set_t *)anth_root_pool[(w)].cpus)); }
static inline int anth_k_worker_index(void *arg) { return ((int)(intptr_t)(arg)); }
static inline void anth_k_yield(void) { ((void)sched_yield()); }
static inline void anth_k_sleep_us(long us) { ((void)usleep((useconds_t)(us))); }
static inline int anth_k_hw_open(int cfg) { return __extension__({ struct perf_event_attr anth_k_a = {0}; anth_k_a.size = sizeof(anth_k_a); anth_k_a.type = PERF_TYPE_HARDWARE; anth_k_a.config = (uint64_t)(cfg); anth_k_a.disabled = 1; anth_k_a.exclude_kernel = 1; anth_k_a.exclude_hv = 1; (int)syscall(SYS_perf_event_open, &anth_k_a, 0, -1, -1, 0); }); }
static inline void anth_k_hw_enable(int fd) { ((void)ioctl((fd), PERF_EVENT_IOC_ENABLE, 0)); }
static inline void anth_k_hw_disable(int fd) { ((void)ioctl((fd), PERF_EVENT_IOC_DISABLE, 0)); }
static inline long anth_k_hw_read(int fd) { return __extension__({ uint64_t anth_k_v = 0; (void)!read((fd), &anth_k_v, sizeof(anth_k_v)); (long)anth_k_v; }); }
static inline void anth_k_die(const char *msg) { (fprintf(stderr, "anthracite: worker pool misuse: %s\n", (msg)), abort()); }
static inline void * anth_k_run_job(void *c, void *j) { return anth_worker_run((c), (j)); }
static inline void * anth_k_context_open(void) { return anth_worker_context_open(); }
#endif /* ANTH_KERNEL_POOL_IMPL */

/* ---- arena allocator storage and syscalls (arena.dats only) ---- */
#if defined(ANTH_KERNEL_ARENA_IMPL) && !defined(ANTH_KERNEL_ARENA_CATS)
#define ANTH_KERNEL_ARENA_CATS
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <unistd.h>
#ifndef MADV_POPULATE_WRITE
#define MADV_POPULATE_WRITE 23
#endif
#define ANTH_ARENA_HEAPS 128
#define ANTH_NCLASS 40
#define ANTH_SEG_PAGES 32
#define ANTH_LARGE_BUCKETS 64
#define ANTH_CLASS_INDEX 2049
#define ANTH_SEG_SHIFT 21
typedef struct {
  uint32_t magic; uint32_t kind; int owner; int next_free; /* owner heap, next cached span (segment + 1, 0 = none) */
  int64_t span; int64_t usable;
  uint8_t page_class[ANTH_SEG_PAGES];
} AnthSegHeader;
_Static_assert(sizeof(AnthSegHeader) <= 65536, "segment header fits page 0");
/* What the threads that free a heap's blocks write: the heap's lock and the list it protects, alone
 * on one line, away from the owner's. */
typedef struct { alignas(ANTH_CACHE_LINE) pthread_mutex_t lock; void *remote; } AnthRemoteLine;
_Static_assert(sizeof(AnthRemoteLine) == ANTH_CACHE_LINE && alignof(AnthRemoteLine) == ANTH_CACHE_LINE, "a heap's lock and remote list fill one cache line");
typedef struct {
  /* Owner-only. */
  alignas(ANTH_CACHE_LINE) void *free_list[ANTH_NCLASS];
  int64_t bump[ANTH_NCLASS], bump_end[ANTH_NCLASS];          /* arena offsets */
  int segment; int next_page; int index;
  _Atomic int owner_slot; /* owner's stats slot + 1: written by the owner (again when an adopting thread takes the heap), read by every freeing thread: relaxed atomic, it is only a statistics tag */
  /* Owner writes, statistics read: relaxed atomics, no RMW. */
  _Atomic uint64_t remote_frees; _Atomic uint64_t segments;
  AnthRemoteLine others;
} AnthHeapRoot;
_Static_assert(sizeof(AnthHeapRoot) % ANTH_CACHE_LINE == 0 && offsetof(AnthHeapRoot, others) % ANTH_CACHE_LINE == 0, "a heap fills whole cache lines, its lock line last");
/* The arena's three locks, each on its own line with the cells it protects (ArenaHeld, arena.dats). */
typedef struct { alignas(ANTH_CACHE_LINE) pthread_mutex_t lock; int64_t committed; int opened; } AnthCommitLine;
typedef struct { alignas(ANTH_CACHE_LINE) pthread_mutex_t lock; int free[ANTH_LARGE_BUCKETS + 1]; } AnthLargeRoot;
typedef struct { alignas(ANTH_CACHE_LINE) pthread_mutex_t lock; int count; int heap[ANTH_ARENA_HEAPS]; } AnthAbandonedRoot;
_Static_assert(sizeof(AnthCommitLine) == ANTH_CACHE_LINE, "the commit lock and its cells fill one cache line");
_Static_assert(sizeof(AnthLargeRoot) % ANTH_CACHE_LINE == 0 && sizeof(AnthAbandonedRoot) % ANTH_CACHE_LINE == 0, "a lock and its table fill whole cache lines");
/* Written while the arena opens, under the commit lock, and only read after: every allocation and
 * free reads it, so no cell that is written later may share its lines. */
typedef struct { alignas(ANTH_CACHE_LINE) char *base; int64_t reserve; int enabled; pthread_key_t heap_key; uint8_t class_of[ANTH_CLASS_INDEX]; } AnthArenaOpened;
_Static_assert(sizeof(AnthArenaOpened) % ANTH_CACHE_LINE == 0, "what the arena opened with fills whole cache lines");
extern AnthHeapRoot anth_root_heaps[ANTH_ARENA_HEAPS];
extern AnthArenaOpened anth_root_arena;
extern void *anth_root_arena_raw;
extern AnthCommitLine anth_root_commit;
extern AnthLargeRoot anth_root_large;
extern AnthAbandonedRoot anth_root_abandoned;
extern alignas(ANTH_CACHE_LINE) _Atomic int64_t anth_root_arena_next;
extern _Atomic int anth_root_heap_count;
extern _Atomic uint64_t anth_root_libc_fallback;
extern uint16_t anth_root_class_size[ANTH_NCLASS];
extern _Thread_local int anth_tls_heap;                     /* heap + 1, 0 = none */
extern _Thread_local int anth_tls_freed_slot;               /* see arena_freed_slot */
void anth_arena_heap_abandon(void *value);
void *anth_arena_populate(void *bytes);
/* Cold ATS2 slow paths (arena.dats): declared cold and out of line so the
 * ready / heap checks of the allocation fast path inline at every call. */
__attribute__((cold, noinline)) void anth_arena_start_init(void);
__attribute__((cold, noinline)) int anth_arena_first_heap(void);

#define ANTH_KERNEL_ARENA_ROOTS() \
  _Pragma("clang diagnostic push") _Pragma("clang diagnostic ignored \"-Wgnu-designator\"") \
  AnthHeapRoot anth_root_heaps[ANTH_ARENA_HEAPS] = {[0 ... ANTH_ARENA_HEAPS - 1] = {.others = {.lock = PTHREAD_MUTEX_INITIALIZER}}}; \
  _Pragma("clang diagnostic pop") \
  AnthCommitLine anth_root_commit = {.lock = PTHREAD_MUTEX_INITIALIZER}; AnthLargeRoot anth_root_large = {.lock = PTHREAD_MUTEX_INITIALIZER}; \
  AnthAbandonedRoot anth_root_abandoned = {.lock = PTHREAD_MUTEX_INITIALIZER}; \
  AnthArenaOpened anth_root_arena; void *anth_root_arena_raw; alignas(ANTH_CACHE_LINE) _Atomic int64_t anth_root_arena_next; \
  _Atomic int anth_root_heap_count; _Atomic uint64_t anth_root_libc_fallback; uint16_t anth_root_class_size[ANTH_NCLASS]; \
  _Thread_local int anth_tls_heap; _Thread_local int anth_tls_freed_slot;

#define ANTH_SEG(s) ((AnthSegHeader *)(anth_root_arena.base + ((int64_t)(s) << ANTH_SEG_SHIFT)))
#define ANTH_H(h) (anth_root_heaps[(h)])
static inline void anth_k_seg_reset(int s) { ((void)memset(ANTH_SEG(s), 0, sizeof(AnthSegHeader))); }
static inline int anth_k_seg_magic(int s) { return ((int)ANTH_SEG(s)->magic); }
static inline void anth_k_seg_set_magic(int s, int v) { ((void)(ANTH_SEG(s)->magic = (uint32_t)(v))); }
static inline int anth_k_seg_kind(int s) { return ((int)ANTH_SEG(s)->kind); }
static inline void anth_k_seg_set_kind(int s, int v) { ((void)(ANTH_SEG(s)->kind = (uint32_t)(v))); }
static inline int anth_k_seg_owner(int s) { return (ANTH_SEG(s)->owner); }
static inline void anth_k_seg_set_owner(int s, int v) { ((void)(ANTH_SEG(s)->owner = (v))); }
static inline int anth_k_seg_next(int s) { return (ANTH_SEG(s)->next_free); }
static inline void anth_k_seg_set_next(int s, int v) { ((void)(ANTH_SEG(s)->next_free = (v))); }
static inline long anth_k_seg_span(int s) { return ((long)ANTH_SEG(s)->span); }
static inline void anth_k_seg_set_span(int s, long v) { ((void)(ANTH_SEG(s)->span = (v))); }
static inline long anth_k_seg_usable(int s) { return ((long)ANTH_SEG(s)->usable); }
static inline void anth_k_seg_set_usable(int s, long v) { ((void)(ANTH_SEG(s)->usable = (v))); }
static inline int anth_k_seg_class(int s, int p) { return ((int)ANTH_SEG(s)->page_class[(p)]); }
static inline void anth_k_seg_set_class(int s, int p, int c) { ((void)(ANTH_SEG(s)->page_class[(p)] = (uint8_t)(c))); }
static inline void * anth_k_heap_free(int h, int c) { return (ANTH_H(h).free_list[(c)]); }
static inline void anth_k_heap_set_free(int h, int c, void *p) { ((void)(ANTH_H(h).free_list[(c)] = (p))); }
static inline long anth_k_heap_bump(int h, int c) { return ((long)ANTH_H(h).bump[(c)]); }
static inline void anth_k_heap_set_bump(int h, int c, long v) { ((void)(ANTH_H(h).bump[(c)] = (v))); }
static inline long anth_k_heap_bump_end(int h, int c) { return ((long)ANTH_H(h).bump_end[(c)]); }
static inline void anth_k_heap_set_bump_end(int h, int c, long v) { ((void)(ANTH_H(h).bump_end[(c)] = (v))); }
static inline int anth_k_heap_segment(int h) { return (ANTH_H(h).segment); }
static inline void anth_k_heap_set_segment(int h, int v) { ((void)(ANTH_H(h).segment = (v))); }
static inline int anth_k_heap_next_page(int h) { return (ANTH_H(h).next_page); }
static inline void anth_k_heap_set_next_page(int h, int v) { ((void)(ANTH_H(h).next_page = (v))); }
static inline void anth_k_heap_set_index(int h, int v) { ((void)(ANTH_H(h).index = (v))); }
static inline long anth_k_heap_remote_frees(int h) { return ((long)atomic_load_explicit(&ANTH_H(h).remote_frees, memory_order_relaxed)); }
static inline void anth_k_heap_set_remote_frees(int h, long v) { atomic_store_explicit(&ANTH_H(h).remote_frees, (uint64_t)(v), memory_order_relaxed); }
static inline long anth_k_heap_segments(int h) { return ((long)atomic_load_explicit(&ANTH_H(h).segments, memory_order_relaxed)); }
static inline void anth_k_heap_set_segments(int h, long v) { atomic_store_explicit(&ANTH_H(h).segments, (uint64_t)(v), memory_order_relaxed); }
static inline void anth_k_heap_lock(int h) { ((void)pthread_mutex_lock(&ANTH_H(h).others.lock)); }
static inline void anth_k_heap_unlock(int h) { ((void)pthread_mutex_unlock(&ANTH_H(h).others.lock)); }
static inline void * anth_k_heap_remote(int h) { return (ANTH_H(h).others.remote); }
static inline void anth_k_heap_set_remote(int h, void *p) { ((void)(ANTH_H(h).others.remote = (p))); }
static inline int anth_k_heap_owner_slot(int h) { return atomic_load_explicit(&ANTH_H(h).owner_slot, memory_order_relaxed); }
static inline void anth_k_heap_set_owner_slot(int h, int v) { atomic_store_explicit(&ANTH_H(h).owner_slot, (v), memory_order_relaxed); }
static inline void * anth_k_heap_address(int h) { return ((void *)&ANTH_H(h)); }
static inline long anth_k_heap_bytes(void) { return ((long)sizeof(AnthHeapRoot)); }
static inline void * anth_k_block_next(void *p) { return (*(void **)(p)); }
static inline void anth_k_block_set_next(void *p, void *q) { ((void)(*(void **)(p) = (q))); }
static inline long anth_k_ptr_off(void *p) { return ((long)((uintptr_t)(p) - (uintptr_t)anth_root_arena.base)); }
static inline void * anth_k_off_ptr(long o) { return ((void *)(anth_root_arena.base + (o))); }
static inline int anth_k_class_size(int c) { return ((int)anth_root_class_size[(c)]); }
static inline void anth_k_set_class_size(int c, int v) { ((void)(anth_root_class_size[(c)] = (uint16_t)(v))); }
static inline int anth_k_class_of(int i) { return ((int)anth_root_arena.class_of[(i)]); }
static inline void anth_k_set_class_of(int i, int v) { ((void)(anth_root_arena.class_of[(i)] = (uint8_t)(v))); }
static inline int anth_k_large_free(int b) { return (anth_root_large.free[(b)]); }
static inline void anth_k_set_large_free(int b, int s) { ((void)(anth_root_large.free[(b)] = (s))); }
static inline int anth_k_abandoned(int i) { return (anth_root_abandoned.heap[(i)]); }
static inline void anth_k_set_abandoned(int i, int h) { ((void)(anth_root_abandoned.heap[(i)] = (h))); }
static inline int anth_k_abandoned_count(void) { return (anth_root_abandoned.count); }
static inline void anth_k_set_abandoned_count(int n) { ((void)(anth_root_abandoned.count = (n))); }
static inline int anth_k_arena_enabled(void) { return (anth_root_arena.enabled); }
static inline void anth_k_arena_set_enabled(int v) { ((void)(anth_root_arena.enabled = (v))); }
static inline long anth_k_arena_reserve(void) { return ((long)anth_root_arena.reserve); }
static inline void anth_k_arena_set_reserve(long v) { ((void)(anth_root_arena.reserve = (v))); }
static inline long anth_k_arena_next_add(long n) { return ((long)atomic_fetch_add_explicit(&anth_root_arena_next, (n), memory_order_relaxed)); }
static inline long anth_k_committed(void) { return ((long)anth_root_commit.committed); }
static inline void anth_k_set_committed(long v) { ((void)(anth_root_commit.committed = (v))); }
static inline int anth_k_arena_opened(void) { return (anth_root_commit.opened); }
static inline void anth_k_arena_set_opened(int v) { ((void)(anth_root_commit.opened = (v))); }
static inline int anth_k_heap_count_add(void) { return atomic_fetch_add_explicit(&anth_root_heap_count, 1, memory_order_relaxed); }
static inline int anth_k_heap_count(void) { return atomic_load_explicit(&anth_root_heap_count, memory_order_relaxed); }
static inline void anth_k_libc_fallback_add(void) { ((void)atomic_fetch_add_explicit(&anth_root_libc_fallback, 1, memory_order_relaxed)); }
static inline long anth_k_libc_fallback(void) { return ((long)atomic_load_explicit(&anth_root_libc_fallback, memory_order_relaxed)); }
static inline void anth_k_commit_lock(void) { ((void)pthread_mutex_lock(&anth_root_commit.lock)); }
static inline void anth_k_commit_unlock(void) { ((void)pthread_mutex_unlock(&anth_root_commit.lock)); }
static inline void anth_k_large_lock(void) { ((void)pthread_mutex_lock(&anth_root_large.lock)); }
static inline void anth_k_large_unlock(void) { ((void)pthread_mutex_unlock(&anth_root_large.lock)); }
static inline void anth_k_abandoned_lock(void) { ((void)pthread_mutex_lock(&anth_root_abandoned.lock)); }
static inline void anth_k_abandoned_unlock(void) { ((void)pthread_mutex_unlock(&anth_root_abandoned.lock)); }
static inline int anth_k_tls_heap(void) { return (anth_tls_heap); }
static inline void anth_k_tls_set_heap(int v) { ((void)(anth_tls_heap = (v))); }
static inline int anth_k_tls_freed_slot(void) { return (anth_tls_freed_slot); }
static inline void anth_k_tls_set_freed_slot(int v) { ((void)(anth_tls_freed_slot = (v))); }
static inline void anth_k_heap_key_create(void) { ((void)pthread_key_create(&anth_root_arena.heap_key, anth_arena_heap_abandon)); }
static inline void anth_k_heap_key_set(int v) { ((void)pthread_setspecific(anth_root_arena.heap_key, (void *)(intptr_t)(v))); }
static inline int anth_k_key_value(void *p) { return ((int)(intptr_t)(p)); }
static inline long anth_k_phys_bytes(void) { return ((long)sysconf(_SC_PHYS_PAGES) * (long)sysconf(_SC_PAGESIZE)); }
static inline void * anth_k_map_reserve(long n) { return mmap(NULL, (size_t)(n), PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0); }
static inline int anth_k_map_failed(void *p) { return ((p) == MAP_FAILED); }
static inline void anth_k_unmap(void *p, long n) { ((void)munmap((p), (size_t)(n))); }
#define anth_k_set_raw(p) ((void)(anth_root_arena_raw = (p)))
static inline long anth_k_raw_off_aligned(void *p) { return ((long)((((uintptr_t)(p) + ((uintptr_t)1 << ANTH_SEG_SHIFT) - 1) & ~(((uintptr_t)1 << ANTH_SEG_SHIFT) - 1)) - (uintptr_t)(p))); }
static inline void anth_k_set_base(void *p, long off) { ((void)(anth_root_arena.base = (char *)(p) + (off))); }
static inline int anth_k_protect(long off, long n) { return mprotect(anth_root_arena.base + (off), (size_t)(n), PROT_READ | PROT_WRITE); }
static inline void anth_k_hugepage(long off, long n) { ((void)madvise(anth_root_arena.base + (off), (size_t)(n), MADV_HUGEPAGE)); }
static inline void anth_k_small_pages(long off, long n) { ((void)madvise(anth_root_arena.base + (off), (size_t)(n), MADV_NOHUGEPAGE)); }
static inline void anth_k_populate(long n) { ((void)madvise(anth_root_arena.base, (size_t)(n), MADV_POPULATE_WRITE)); }
static inline void anth_k_populate_start(long n) { __extension__({ pthread_t anth_k_t; pthread_attr_t anth_k_at; pthread_attr_init(&anth_k_at); pthread_attr_setdetachstate(&anth_k_at, PTHREAD_CREATE_DETACHED); (void)pthread_create(&anth_k_t, &anth_k_at, anth_arena_populate, (void *)(intptr_t)(n)); pthread_attr_destroy(&anth_k_at); }); }
static inline long anth_k_populate_bytes(void *p) { return ((long)(intptr_t)(p)); }
static inline void * anth_k_libc_malloc(long n) { return malloc((size_t)(n)); }
static inline void * anth_k_libc_realloc(void *p, long n) { return realloc((p), (size_t)(n)); }
static inline void anth_k_libc_free(void *p) { free(p); }
static inline void anth_k_zero(void *p, long n) { ((void)memset((p), 0, (size_t)(n))); }
static inline void anth_k_copy(void *d, void *s, long n) { ((void)memcpy((d), (s), (size_t)(n))); }
static inline long anth_k_size_lint(size_t n) { return ((long)(n)); }
static inline size_t anth_k_lint_size(long n) { return ((size_t)(n)); }
static inline long anth_k_size_max(void) { return ((long)PTRDIFF_MAX); }
static inline void anth_k_arena_die(const char *msg) { (fprintf(stderr, "anthracite: arena invariant violated: %s\n", (msg)), abort()); }
#endif /* ANTH_KERNEL_ARENA_IMPL */
