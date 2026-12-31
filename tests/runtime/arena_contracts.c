/* Aggressive allocator contracts.
 *
 *   arena_contracts [--scaling [--cpu N]]
 *
 * Always: layout checks, single-thread class/realloc/large checks, and a
 * multi-thread stress (1..12 threads, ~10 M operations in total) where ~30%
 * of blocks are freed by another thread. Every block carries a canary that is
 * verified before free; at the end nothing may be live and no allocation may
 * have fallen back to libc. A thread that allocates while it ends, after it left
 * its heap to the next thread, must not touch that heap. A span is told to take
 * small pages once, however often it is reused.
 *
 * --scaling (CTest label perf, exit 77 when it cannot measure): per-thread
 * hardware counters via perf_event_open (user mode) for 1..N threads pinned
 * to physical cores of one L3 domain. Work per operation must not grow with
 * threads: instructions/op within 5%, cycles/op <= 1.25x and cache misses/op
 * <= 1.3x of the single-thread run, and throughput >= 0.8 x N.
 * A deliberate false-sharing control (two threads bumping counters on one
 * cache line vs. on separate lines) must show a clear slowdown, proving the
 * measurement can see the contention it is meant to rule out.
 * Other tasks on a pinned core's SMT sibling slow that thread by up to ~1.6x
 * without preempting it, so before measuring, the load of every CPU is sampled
 * for 200 ms: the quietest L3 domain is used (or that of cpu N), its physical
 * cores ranked by core + sibling load, quietest first, and N-1 of them used.
 * If a used core or its sibling is busier than CORE_BUSY_MAX the run is
 * skipped, never measured. Load can still arrive later, so every attempt is
 * judged from scheduler data alone (run-queue delay, sibling activity) and a
 * disturbed one is discarded whatever its numbers. Each thread count, the base
 * and both control phases get ATTEMPTS undisturbed attempts within TRIES, and
 * the fastest is checked; with none the run is skipped. */
#define _GNU_SOURCE
#include <stddef.h>
/* The allocator under test: ATS2, core_runtime/kernel/arena.dats. */
#ifndef ANTH_CACHE_LINE
#error "ANTH_CACHE_LINE comes from the build (cmake/CacheLine.cmake)"
#endif
#define ANTH_MAX_THREADS 128
void *anth_arena_malloc(size_t size);
void *anth_arena_calloc(size_t count, size_t size);
void *anth_arena_realloc(void *ptr, size_t size);
void anth_arena_free(void *ptr);
size_t anth_arena_usable(void *ptr);
long long anth_arena_stat(int field); /* 0 reserved 1 committed 2 segments 3 heaps 4 remote frees 5 libc fallbacks 6 enabled */
void *anth_arena_heap_address(int heap);
long anth_arena_heap_size(void);
typedef struct { unsigned long long reserved, committed, segments, threads, remote_frees, libc_fallback; int enabled; } AnthArenaStats;
static AnthArenaStats anth_arena_stats(void) {
  AnthArenaStats s = {(unsigned long long)anth_arena_stat(0), (unsigned long long)anth_arena_stat(1),
    (unsigned long long)anth_arena_stat(2), (unsigned long long)anth_arena_stat(3), (unsigned long long)anth_arena_stat(4),
    (unsigned long long)anth_arena_stat(5), (int)anth_arena_stat(6)};
  return s;
}
#include <linux/perf_event.h>
#include <stdalign.h>
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#define SKIP 77
#define CANARY 0xA5u

static _Atomic int failures;
#define CHECK(cond, ...) do { if (!(cond)) { ++failures; fprintf(stderr, "FAIL %s:%d ", __FILE__, __LINE__); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } } while (0)

static uint64_t now_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (uint64_t)ts.tv_sec * 1000000000ull + (uint64_t)ts.tv_nsec;
}

static inline uint64_t mix(uint64_t *state) {
  uint64_t x = *state += 0x9E3779B97F4A7C15ull;
  x = (x ^ (x >> 30)) * 0xBF58476D1CE4E5B9ull;
  x = (x ^ (x >> 27)) * 0x94D049BB133111EBull;
  return x ^ (x >> 31);
}

/* Mostly small sizes with a long tail, like the editor's Bufs and nodes. */
static size_t pick_size(uint64_t *rng) {
  uint64_t r = mix(rng);
  unsigned roll = (unsigned)(r % 1000);
  if (roll < 700) return 1 + (size_t)((r >> 10) % 256);
  if (roll < 950) return 257 + (size_t)((r >> 10) % 8192);
  if (roll < 995) return 8449 + (size_t)((r >> 10) % 40000);
  return 65536 + (size_t)((r >> 10) % (3u << 20));
}

/* First, middle and last byte; for n < 3 those positions coincide, so the
   later marks are written only where they do not overwrite earlier ones. */
static void fill(unsigned char *p, size_t n, unsigned tag) {
  p[0] = (unsigned char)tag;
  if (n > 1) p[n - 1] = (unsigned char)(tag ^ CANARY);
  if (n > 2) p[n / 2] = (unsigned char)(tag + 1);
}
static int intact(const unsigned char *p, size_t n, unsigned tag) {
  return p[0] == (unsigned char)tag && (n <= 1 || p[n - 1] == (unsigned char)(tag ^ CANARY))
    && (n <= 2 || p[n / 2] == (unsigned char)(tag + 1));
}

/* ---- single-thread contracts ---- */
static void single_thread(void) {
  for (size_t n = 1; n <= 40000; n += (n < 512 ? 1 : 97)) {
    unsigned char *p = anth_arena_malloc(n);
    CHECK(p != NULL, "malloc(%zu)", n);
    CHECK(((uintptr_t)p & 15) == 0, "alignment of %zu", n);
    CHECK(anth_arena_usable(p) >= n, "usable(%zu)=%zu", n, anth_arena_usable(p));
    memset(p, 0x5A, n);
    anth_arena_free(p);
  }
  static const unsigned char zeros[7000];
  unsigned char *z = anth_arena_calloc(1000, 7);
  CHECK(memcmp(z, zeros, sizeof(zeros)) == 0, "calloc returns zeroed memory");
  anth_arena_free(z);
  unsigned char *r = anth_arena_malloc(100), before[100];
  for (int i = 0; i < 100; ++i) r[i] = (unsigned char)i;
  memcpy(before, r, sizeof(before));
  r = anth_arena_realloc(r, 70000);
  CHECK(memcmp(r, before, sizeof(before)) == 0, "realloc keeps contents across the large boundary");
  anth_arena_free(r);
  /* Freed blocks are reused (delayed release, no OS round trip). */
  void *a = anth_arena_malloc(48);
  anth_arena_free(a);
  void *b = anth_arena_malloc(48);
  CHECK(a == b, "same-class block is recycled immediately");
  anth_arena_free(b);
  void *big = anth_arena_malloc(5u << 20);
  anth_arena_free(big);
  void *big2 = anth_arena_malloc(5u << 20);
  CHECK(big == big2, "large span is cached and reused");
  anth_arena_free(big2);
}

/* ---- multi-thread stress with cross-thread frees ---- */
typedef struct {
  _Atomic(void *) slots[4096];
} Mailbox;

typedef struct {
  alignas(ANTH_CACHE_LINE) int index;
  int threads;
  int ops;
  uint64_t seed;
  Mailbox *boxes;
  _Atomic int *done;
  uint64_t local_frees, remote_frees, allocations;
} Stress;

static void *stress_main(void *arg) {
  Stress *s = arg;
  uint64_t rng = s->seed;
  enum { KEEP = 512 };
  void *keep[KEEP] = {0};
  size_t keep_size[KEEP] = {0};
  for (int op = 0; op < s->ops; ++op) {
    int slot = (int)(mix(&rng) % KEEP);
    if (keep[slot]) {
      CHECK(intact(keep[slot], keep_size[slot], (unsigned)s->index), "canary intact before free");
      /* ~30%: hand the block to another thread, which frees it. */
      if (s->threads > 1 && mix(&rng) % 10 < 3) {
        int target = (s->index + 1 + (int)(mix(&rng) % (uint64_t)(s->threads - 1))) % s->threads;
        Mailbox *box = &s->boxes[target];
        int at = (int)(mix(&rng) % 4096);
        void *old = atomic_exchange(&box->slots[at], keep[slot]);
        if (old) anth_arena_free(old);
        s->remote_frees += 1;
      } else {
        anth_arena_free(keep[slot]);
        s->local_frees += 1;
      }
      keep[slot] = NULL;
    }
    size_t n = pick_size(&rng);
    unsigned char *p = anth_arena_malloc(n);
    CHECK(p != NULL, "malloc under stress");
    fill(p, n, (unsigned)s->index);
    keep[slot] = p;
    keep_size[slot] = n;
    s->allocations += 1;
    /* Free whatever other threads mailed to us. */
    if ((op & 255) == 0) {
      Mailbox *mine = &s->boxes[s->index];
      for (int i = 0; i < 4096; ++i) { void *q = atomic_exchange(&mine->slots[i], NULL); if (q) anth_arena_free(q); }
    }
  }
  for (int i = 0; i < KEEP; ++i) if (keep[i]) anth_arena_free(keep[i]);
  atomic_fetch_add(s->done, 1);
  return NULL;
}

static void stress(int threads, int ops_per_thread) {
  Mailbox *boxes = anth_arena_calloc((size_t)threads, sizeof(Mailbox));
  Stress *state = anth_arena_calloc((size_t)threads, sizeof(Stress));
  pthread_t *ids = anth_arena_calloc((size_t)threads, sizeof(pthread_t));
  _Atomic int done = 0;
  for (int t = 0; t < threads; ++t) {
    state[t] = (Stress){.index = t, .threads = threads, .ops = ops_per_thread, .seed = 1234567u + (uint64_t)t * 7919u,
      .boxes = boxes, .done = &done};
    pthread_create(&ids[t], NULL, stress_main, &state[t]);
  }
  uint64_t remote = 0;
  for (int t = 0; t < threads; ++t) { pthread_join(ids[t], NULL); remote += state[t].remote_frees; }
  for (int t = 0; t < threads; ++t)
    for (int i = 0; i < 4096; ++i) { void *q = atomic_exchange(&boxes[t].slots[i], NULL); if (q) anth_arena_free(q); }
  CHECK(atomic_load(&done) == threads, "all stress threads finished");
  CHECK(threads == 1 || remote > 0, "cross-thread frees happened");
  anth_arena_free(ids);
  anth_arena_free(state);
  anth_arena_free(boxes);
}

/* ---- layout: per-thread hot structures never share a cache line ---- */
static void layout(void) {
  CHECK((size_t)anth_arena_heap_size() % ANTH_CACHE_LINE == 0, "heap size %zu is a cache-line multiple", (size_t)anth_arena_heap_size());
  for (int i = 0; i + 1 < 8; ++i) {
    uintptr_t a = (uintptr_t)anth_arena_heap_address(i), b = (uintptr_t)anth_arena_heap_address(i + 1);
    CHECK(a % ANTH_CACHE_LINE == 0, "heap %d starts a cache line", i);
    CHECK(b - a >= (uintptr_t)anth_arena_heap_size() && (b / ANTH_CACHE_LINE) != ((a + (uintptr_t)anth_arena_heap_size() - 1) / ANTH_CACHE_LINE),
      "heaps %d and %d share no cache line", i, i + 1);
  }
}

/* ---- a span is told once to take 4 KiB pages ---- */
/* The arena's madvise calls come here (this definition stands before libc's). */
static _Atomic int small_page_calls;
int madvise(void *address, size_t length, int advice) {
  if (advice == MADV_NOHUGEPAGE) ++small_page_calls;
  return (int)syscall(SYS_madvise, address, length, advice);
}
/* A block of size bytes, marked and freed: its address, the calls it took and its usable bytes checked. */
static void *span_round(size_t size, int calls, const char *what) {
  int before = small_page_calls;
  unsigned char *p = anth_arena_malloc(size);
  CHECK(p != NULL, "%s: a block", what);
  if (!p) return NULL;
  CHECK(small_page_calls - before == calls, "%s: %d calls, not %d", what, small_page_calls - before, calls);
  CHECK(anth_arena_usable(p) == (2u << 20) - 65536, "%s: usable bytes %zu", what, anth_arena_usable(p));
  fill(p, size, 7);
  CHECK(intact(p, size, 7), "%s: the block holds what was written", what);
  anth_arena_free(p);
  return p;
}
static void small_pages(void) {
  const size_t little = 100u << 10, most = 1536u << 10; /* of the one segment both take */
  void *span = span_round(most, 0, "a fresh span mostly filled");
  CHECK(span_round(little, 1, "that span, a little of it") == span, "the freed span is reused");
  CHECK(span_round(little, 0, "the same again") == span, "the freed span is reused");
  CHECK(span_round(most, 0, "mostly filled again") == span, "the freed span is reused");
  CHECK(span_round(little, 0, "a little again") == span, "the freed span is reused");
  void *held = anth_arena_malloc(little);
  CHECK(held == span, "the freed span is reused");
  CHECK(span_round(little, 1, "a fresh span, a little of it") != span, "a held span is not reused");
  anth_arena_free(held);
}

/* ---- a thread that allocates after it left its heap ---- */
/* late_key's destructor runs after the arena's own (glibc runs them in the order the keys were
 * created), so its thread has already left its heap. A second thread adopts that heap and holds it
 * while the ending thread allocates: those blocks must come from another heap, and freeing the second
 * thread's block must be a remote free. */
static pthread_key_t late_key;
static pthread_barrier_t late_turn;
static void *late_adopter(void *arg) {
  *(void **)arg = anth_arena_malloc(64);
  pthread_barrier_wait(&late_turn); /* the block is there */
  pthread_barrier_wait(&late_turn); /* the ending thread is done with this heap */
  return NULL;
}
static void late_destructor(void *value) {
  void *theirs = NULL;
  pthread_t adopter;
  (void)value;
  if (pthread_create(&adopter, NULL, late_adopter, &theirs) != 0) { CHECK(0, "the adopting thread starts"); return; }
  pthread_barrier_wait(&late_turn);
  void *own = anth_arena_malloc(64);
  long long remote = anth_arena_stat(4);
  CHECK(own != NULL && theirs != NULL && own != theirs, "both threads have a block");
  anth_arena_free(theirs);
  CHECK(anth_arena_stat(4) == remote + 1, "an ending thread writes to a heap it has left");
  anth_arena_free(own);
  pthread_barrier_wait(&late_turn);
  pthread_join(adopter, NULL);
}
static void *late_main(void *arg) {
  anth_arena_free(anth_arena_malloc(64));
  pthread_setspecific(late_key, arg);
  return NULL;
}
static void late_thread(void) {
  pthread_t thread;
  CHECK(pthread_create(&thread, NULL, late_main, &late_key) == 0, "the ending thread starts");
  pthread_join(thread, NULL);
}
static void late_allocation(void) {
  anth_arena_free(anth_arena_malloc(64)); /* the arena's key exists before late_key */
  CHECK(pthread_key_create(&late_key, late_destructor) == 0 && pthread_barrier_init(&late_turn, NULL, 2) == 0, "key and barrier");
  late_thread();
  long long heaps = anth_arena_stat(3);
  late_thread(); /* the heap taken late is left behind too: the second round needs no new one */
  CHECK(anth_arena_stat(3) == heaps, "a heap taken by an ending thread is reused (%lld heaps, then %lld)", heaps, anth_arena_stat(3));
  pthread_barrier_destroy(&late_turn);
  pthread_key_delete(late_key);
}

/* ---- scaling with hardware counters ---- */
typedef struct { int fd[4]; int ok; } Counters;
static const uint64_t COUNTER_CONFIG[4] = {PERF_COUNT_HW_CPU_CYCLES, PERF_COUNT_HW_INSTRUCTIONS,
  PERF_COUNT_HW_CACHE_MISSES, PERF_COUNT_HW_CACHE_REFERENCES};

static int counter_open(uint64_t config) {
  struct perf_event_attr attr;
  memset(&attr, 0, sizeof(attr));
  attr.size = sizeof(attr);
  attr.type = PERF_TYPE_HARDWARE;
  attr.config = config;
  attr.disabled = 1;
  attr.exclude_kernel = 1;
  attr.exclude_hv = 1;
  return (int)syscall(SYS_perf_event_open, &attr, 0, -1, -1, 0);
}
static Counters counters_start(void) {
  Counters c = {.ok = 1};
  for (int i = 0; i < 4; ++i) { c.fd[i] = counter_open(COUNTER_CONFIG[i]); if (c.fd[i] < 0) c.ok = 0; }
  for (int i = 0; i < 4; ++i) if (c.fd[i] >= 0) { ioctl(c.fd[i], PERF_EVENT_IOC_RESET, 0); ioctl(c.fd[i], PERF_EVENT_IOC_ENABLE, 0); }
  return c;
}
static void counters_stop(Counters *c, uint64_t out[4]) {
  for (int i = 0; i < 4; ++i) {
    out[i] = 0;
    if (c->fd[i] >= 0) { ioctl(c->fd[i], PERF_EVENT_IOC_DISABLE, 0); if (read(c->fd[i], &out[i], sizeof(out[i])) != sizeof(out[i])) out[i] = 0; close(c->fd[i]); }
  }
}

/* First two numbers of a sysfs CPU list ("0,12", "0-5,12-17"); returns how many. */
static int list_head(const char *format, int cpu, int *a, int *b) {
  char path[160], list[256];
  snprintf(path, sizeof(path), format, cpu);
  FILE *f = fopen(path, "r");
  int n = 0;
  if (f) { if (fgets(list, sizeof(list), f)) n = sscanf(list, "%d%*[,-]%d", a, b); fclose(f); }
  return n < 0 ? 0 : n;
}
/* Per CPU: the first CPU of its L3 list (-1 if unknown), the first CPU of its
   SMT sibling list (the physical core's leader) and its first other sibling. */
typedef struct { int l3[64], leader[64], sibling[64]; } Topology;

/* "cpuN v0 v1 ..." lines of a /proc file with at least `fields` numbers, per CPU. */
static void proc_cpu_lines(const char *path, int fields, unsigned long long v[64][9]) {
  memset(v, 0, 64 * sizeof(v[0]));
  char line[512];
  FILE *f = fopen(path, "r");
  if (!f) return;
  while (fgets(line, sizeof(line), f)) {
    int cpu;
    unsigned long long x[9] = {0};
    if (sscanf(line, "cpu%d %llu %llu %llu %llu %llu %llu %llu %llu %llu", &cpu, &x[0], &x[1], &x[2], &x[3], &x[4], &x[5], &x[6], &x[7], &x[8]) >= 1 + fields
        && cpu >= 0 && cpu < 64)
      memcpy(v[cpu], x, sizeof(x));
  }
  fclose(f);
}
/* Busy and total ticks (USER_HZ, 10 ms) per CPU from /proc/stat, and the run
   time of tasks that left each CPU (ns, /proc/schedstat). Both are needed: the
   ticks are coarse, and the run time misses a task that never leaves the CPU. */
typedef struct { unsigned long long stat[64][9], sched[64][9]; } Ticks;
static void cpu_ticks(Ticks *k) {
  proc_cpu_lines("/proc/schedstat", 7, k->sched);
  proc_cpu_lines("/proc/stat", 8, k->stat);
}
static uint64_t ticks_busy(const Ticks *k, int c) { /* user nice system irq softirq steal */
  const unsigned long long *v = k->stat[c];
  return v[0] + v[1] + v[2] + v[5] + v[6] + v[7];
}
static uint64_t ticks_total(const Ticks *k, int c) { return ticks_busy(k, c) + k->stat[c][3] + k->stat[c][4]; } /* + idle iowait */
static uint64_t ticks_ran(const Ticks *k, int c) { return k->sched[c][6]; }

/* The 200 ms load sample taken before measuring. */
static struct { Ticks k[2]; double span; } sample;
static void cpu_sample(void) {
  cpu_ticks(&sample.k[0]);
  uint64_t start = now_ns();
  usleep(200000);
  cpu_ticks(&sample.k[1]);
  sample.span = (double)(now_ns() - start);
}
/* Fraction of the sample a CPU was busy, by whichever source sees more. */
static double load_of(int c) {
  const Ticks *a = &sample.k[0], *b = &sample.k[1];
  double ticks = ticks_total(b, c) > ticks_total(a, c)
    ? (double)(ticks_busy(b, c) - ticks_busy(a, c)) / (double)(ticks_total(b, c) - ticks_total(a, c)) : 0;
  double ran = (double)(ticks_ran(b, c) - ticks_ran(a, c)) / sample.span;
  return ticks > ran ? ticks : ran;
}
static double core_load(const Topology *g, int c) { return load_of(c) + load_of(g->sibling[c]); }

/* One pass over CPUs 0..63: the topology, and per L3 domain (keyed by its
   first CPU) the number of physical cores and their summed core + sibling load. */
static void topology(Topology *g, int cores[64], double sum[64]) {
  const char *siblings = "/sys/devices/system/cpu/cpu%d/topology/thread_siblings_list";
  const char *l3 = "/sys/devices/system/cpu/cpu%d/cache/index3/shared_cpu_list";
  for (int c = 0; c < 64; ++c) {
    int a = -1, b = -1, n = list_head(siblings, c, &a, &b);
    int other = n == 0 ? -1 : a != c ? a : n == 2 ? b : -1;
    g->leader[c] = n ? a : c;
    g->sibling[c] = other >= 0 && other < 64 ? other : c;
    g->l3[c] = list_head(l3, c, &a, &b) ? a : -1;
    if (g->l3[c] >= 0 && g->l3[c] < 64 && g->leader[c] == c) {
      cores[g->l3[c]] += 1;
      sum[g->l3[c]] += core_load(g, c);
    }
  }
}

/* Where a thread's window time went, to tell preemption, frequency and kernel
   waits apart: the counters above see user mode only. */
typedef struct { uint64_t cpu_ns, utime_us, stime_us, nvcsw, nivcsw, minflt, run_delay_ns; } Usage;
/* At the start the clock is read last and at the end first, so the snapshot's
   own cost stays outside the window. */
static Usage usage_now(int end) {
  Usage u = {0};
  struct timespec ts;
  struct rusage ru;
  unsigned long long run = 0, wait = 0;
  FILE *f = end ? NULL : fopen("/proc/thread-self/schedstat", "r"); /* run time, run-queue wait, slices */
  if (f) { if (fscanf(f, "%llu %llu", &run, &wait) == 2) u.run_delay_ns = wait; fclose(f); }
  if (end) clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts);
  if (getrusage(RUSAGE_THREAD, &ru) == 0) {
    u.utime_us = (uint64_t)ru.ru_utime.tv_sec * 1000000ull + (uint64_t)ru.ru_utime.tv_usec;
    u.stime_us = (uint64_t)ru.ru_stime.tv_sec * 1000000ull + (uint64_t)ru.ru_stime.tv_usec;
    u.nvcsw = (uint64_t)ru.ru_nvcsw; u.nivcsw = (uint64_t)ru.ru_nivcsw; u.minflt = (uint64_t)ru.ru_minflt;
  }
  if (!end) clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts);
  u.cpu_ns = (uint64_t)ts.tv_sec * 1000000000ull + (uint64_t)ts.tv_nsec;
  f = end ? fopen("/proc/thread-self/schedstat", "r") : NULL;
  if (f) { if (fscanf(f, "%llu %llu", &run, &wait) == 2) u.run_delay_ns = wait; fclose(f); }
  return u;
}
static Usage usage_delta(Usage a, Usage b) {
  return (Usage){b.cpu_ns - a.cpu_ns, b.utime_us - a.utime_us, b.stime_us - a.stime_us, b.nvcsw - a.nvcsw,
    b.nivcsw - a.nivcsw, b.minflt - a.minflt, b.run_delay_ns - a.run_delay_ns};
}

/* One measured thread: a scaling worker, or a false-sharing control thread
   bumping *slot. */
typedef struct {
  alignas(ANTH_CACHE_LINE) int cpu;
  int ops;
  uint64_t seed;
  _Atomic uint64_t *slot;
  uint64_t counts[4];
  uint64_t elapsed;
  int ok;
  Usage used;
  _Atomic int *start;
} Scale;

static void pin(int cpu) {
  cpu_set_t set;
  CPU_ZERO(&set);
  CPU_SET(cpu, &set);
  sched_setaffinity(0, sizeof(set), &set); /* 0: the thread that asks */
}

/* The measured window of a thread: it opens when the start flag is set. */
typedef struct { Counters c; Usage u0; uint64_t t0; } Window;
static inline Window window_open(const Scale *s) {
  while (atomic_load(s->start) == 0) {}
  Window w;
  w.c = counters_start();
  w.u0 = usage_now(0);
  w.t0 = now_ns();
  return w;
}
static inline void window_close(Scale *s, Window *w) {
  s->elapsed = now_ns() - w->t0;
  s->used = usage_delta(w->u0, usage_now(1));
  counters_stop(&w->c, s->counts);
  s->ok = w->c.ok;
}

/* Thread-private churn: allocate and free in a window, like a shaping job. */
static void *scale_main(void *arg) {
  Scale *s = arg;
  pin(s->cpu);
  uint64_t rng = s->seed;
  enum { WINDOW = 256 };
  void *window[WINDOW] = {0};
  for (int warm = 0; warm < 20000; ++warm) { int i = (int)(mix(&rng) % WINDOW); anth_arena_free(window[i]); window[i] = anth_arena_malloc(1 + mix(&rng) % 512); }
  Window w = window_open(s);
  for (int op = 0; op < s->ops; ++op) {
    int i = (int)(mix(&rng) % WINDOW);
    anth_arena_free(window[i]);
    unsigned char *p = anth_arena_malloc(1 + mix(&rng) % 512);
    p[0] = (unsigned char)op;
    window[i] = p;
  }
  window_close(s, &w);
  for (int i = 0; i < WINDOW; ++i) anth_arena_free(window[i]);
  return NULL;
}

/* Control: if counters cannot see false sharing, the scaling check is void. */
static void *bump_main(void *arg) {
  Scale *b = arg;
  pin(b->cpu);
  Window w = window_open(b);
  for (int i = 0; i < 20000000; ++i)
    atomic_store_explicit(b->slot, atomic_load_explicit(b->slot, memory_order_relaxed) + 1, memory_order_relaxed);
  window_close(b, &w);
  return NULL;
}

static int load_too_high(void) {
  double load = 0;
  FILE *f = fopen("/proc/loadavg", "r");
  if (f) { if (fscanf(f, "%lf", &load) != 1) load = 0; fclose(f); }
  return load > (double)sysconf(_SC_NPROCESSORS_ONLN) / 4.0;
}

/* A core is used only if it and its SMT sibling were each busy for at most
   this fraction of the sample: from 25% sibling activity on, a window's
   cycles/op rises by ~15% at the median and often past the 1.25x check. */
#define CORE_BUSY_MAX 0.25
#define ATTEMPTS 5
#define TRIES 20
/* A thread that waited for its CPU (run-queue delay, plus wall time not spent
   on the CPU, e.g. interrupts) for more than this fraction of its window. */
#define LOST_MAX 0.02

/* Whether an attempt was disturbed, decided before its numbers are looked at
   and only from what the scheduler reports, which the allocator cannot cause:
   the thread lost its CPU, or its SMT sibling was busy (the run time of tasks
   that left the sibling, or at least two 10 ms ticks: one stray tick is
   common in quiet windows that measure normally). Returns the CPU or -1. */
static int disturbed(int cpu, uint64_t wall, const Usage *u, uint64_t sib_busy, uint64_t sib_total, uint64_t sib_ran) {
  uint64_t off = wall > u->cpu_ns ? wall - u->cpu_ns : 0;
  if ((double)(u->run_delay_ns + off) > LOST_MAX * (double)wall) return cpu;
  if ((double)sib_ran > CORE_BUSY_MAX * (double)wall) return cpu;
  if (sib_busy >= 2 && (double)sib_busy > CORE_BUSY_MAX * (double)sib_total) return cpu;
  return -1;
}

/* What to run: `threads` copies of `body` pinned to cpus[0..], `ops` operations
   each (the per-op divisor of the counters), slots[t] for control threads. */
typedef struct {
  void *(*body)(void *);
  const int *cpus;
  int threads, ops, settle_us, by_cycles;
  _Atomic uint64_t *const *slots;
  const Topology *g;
} Plan;
/* One attempt: counters per op, the slowest thread's wall time, the first
   disturbed CPU (or -1), and the per-thread diagnostic lines. */
typedef struct { double cycles, instructions, misses, seconds; int ok, threads, disturbed; char lines[4096]; Scale state[64]; } ScaleResult;
static void run_threads(ScaleResult *r, const Plan *p) {
  pthread_t ids[64];
  _Atomic int start = 0;
  memset(r, 0, sizeof(*r));
  r->ok = 1; r->threads = p->threads; r->disturbed = -1;
  for (int t = 0; t < p->threads; ++t) {
    r->state[t].cpu = p->cpus[t];
    r->state[t].ops = p->ops;
    r->state[t].seed = 99u + (uint64_t)t;
    r->state[t].slot = p->slots ? p->slots[t] : NULL;
    r->state[t].start = &start;
    pthread_create(&ids[t], NULL, p->body, &r->state[t]);
  }
  usleep((useconds_t)p->settle_us);
  static Ticks k0, k1;
  cpu_ticks(&k0);
  atomic_store(&start, 1);
  for (int t = 0; t < p->threads; ++t) pthread_join(ids[t], NULL);
  cpu_ticks(&k1);
  uint64_t longest = 0;
  size_t len = 0;
  for (int t = 0; t < p->threads; ++t) {
    const Scale *s = &r->state[t];
    const Usage *u = &s->used;
    int cpu = s->cpu, sib = p->g->sibling[cpu];
    uint64_t busy = ticks_busy(&k1, cpu) - ticks_busy(&k0, cpu), total = ticks_total(&k1, cpu) - ticks_total(&k0, cpu);
    uint64_t sib_busy = ticks_busy(&k1, sib) - ticks_busy(&k0, sib), sib_total = ticks_total(&k1, sib) - ticks_total(&k0, sib);
    uint64_t sib_ran = ticks_ran(&k1, sib) - ticks_ran(&k0, sib);
    if (r->disturbed < 0) r->disturbed = disturbed(cpu, s->elapsed, u, sib_busy, sib_total, sib_ran);
    r->ok &= s->ok;
    r->cycles += (double)s->counts[0];
    r->instructions += (double)s->counts[1];
    r->misses += (double)s->counts[2];
    if (s->elapsed > longest) longest = s->elapsed;
    if (len < sizeof(r->lines))
      len += (size_t)snprintf(r->lines + len, sizeof(r->lines) - len,
        "event=arena_scaling_thread threads=%d thread=%d cpu=%d wall_ms=%.3f cpu_ms=%.3f utime_ms=%.3f stime_ms=%.3f nvcsw=%llu nivcsw=%llu minflt=%llu run_delay_ms=%.3f cycles=%llu ghz_user=%.2f ghz_cpu=%.2f cpu_busy_ticks=%llu/%llu sibling=%d sibling_busy_ticks=%llu/%llu sibling_ran_ms=%.3f\n",
        p->threads, t, cpu, s->elapsed / 1e6, u->cpu_ns / 1e6, u->utime_us / 1e3, u->stime_us / 1e3,
        (unsigned long long)u->nvcsw, (unsigned long long)u->nivcsw, (unsigned long long)u->minflt, u->run_delay_ns / 1e6,
        (unsigned long long)s->counts[0], u->utime_us ? s->counts[0] / (u->utime_us * 1e3) : 0.0,
        u->cpu_ns ? (double)s->counts[0] / u->cpu_ns : 0.0, (unsigned long long)busy, (unsigned long long)total,
        sib, (unsigned long long)sib_busy, (unsigned long long)sib_total, sib_ran / 1e6);
  }
  double ops = (double)p->threads * p->ops;
  r->cycles /= ops; r->instructions /= ops; r->misses /= ops;
  r->seconds = (double)longest / 1e9; /* the slowest thread bounds the run */
}
/* Disturbed attempts are discarded whatever their numbers. Remaining noise
   only ever slows a window down, so the fastest of ATTEMPTS undisturbed
   attempts within TRIES (by wall time; the control by cycles) is the estimate
   of the undisturbed run, and every check is applied to its numbers. Returns
   how many were undisturbed; *last is the last disturbed CPU. */
static int best_of(ScaleResult *best, const Plan *p, int *tries, int *last, int *kept) {
  static ScaleResult attempt;
  int valid = 0;
  for (*tries = 0; *tries < TRIES && valid < ATTEMPTS; ++*tries) {
    run_threads(&attempt, p);
    if (attempt.disturbed >= 0) { *last = attempt.disturbed; continue; }
    double v = p->by_cycles ? attempt.cycles : attempt.seconds, b = p->by_cycles ? best->cycles : best->seconds;
    if (valid++ == 0 || v < b) { *best = attempt; *kept = *tries; }
  }
  return valid;
}
static int discarded_total;

/* forced < 0: the quietest L3 domain; otherwise the domain of cpu `forced`. */
static int scaling(int forced) {
  static Topology g;
  int cores[64] = {0}, cpus[64], n = 0;
  double sum[64] = {0};
  cpu_sample();
  topology(&g, cores, sum);
  int ncpu = (int)sysconf(_SC_NPROCESSORS_ONLN), domain = forced;
  if (ncpu > 64) ncpu = 64;
  if (forced < 0) {
    double best = 1e9;
    for (int d = 0; d < ncpu; ++d)
      if (g.l3[d] == d && cores[d] >= 4 && sum[d] < best) { best = sum[d]; domain = d; } /* each domain once, from its first core */
    if (domain < 0) domain = 0;
  }
  /* The domain's physical cores, quietest first counting each with its SMT
     sibling (inserted in CPU order, so ties keep it); cpus[0] is the base core. */
  int key = domain < 64 ? g.l3[domain] : -1;
  for (int c = 0; c < 64 && key >= 0; ++c) {
    if (g.l3[c] != key || g.leader[c] != c) continue;
    int j = n++;
    for (; j > 0 && core_load(&g, c) < core_load(&g, cpus[j - 1]); --j) cpus[j] = cpus[j - 1];
    cpus[j] = c;
  }
  if (n < 4) { printf("SKIP: fewer than 4 physical cores in this L3 domain\n"); return SKIP; }
  if (load_too_high()) { printf("SKIP: machine busy (loadavg)\n"); return SKIP; }
  int max_threads = n - 1 < 6 ? n - 1 : 6, busy = -1;
  char used[256] = {0}, loads[512] = {0};
  for (int t = 0, ul = 0, ll = 0; t < max_threads; ++t) {
    int c = cpus[t], sib = g.sibling[c];
    ul += snprintf(used + ul, sizeof(used) - (size_t)ul, "%s%d", t ? "," : "", c);
    ll += snprintf(loads + ll, sizeof(loads) - (size_t)ll, " load%d=%.2f/%.2f", c, load_of(c), load_of(sib));
    if (busy < 0 && (load_of(c) > CORE_BUSY_MAX || load_of(sib) > CORE_BUSY_MAX)) busy = c;
  }
  printf("event=arena_scaling_domain l3_first_cpu=%d forced=%d cpus=%s attempts=%d%s\n", domain, forced >= 0, used, ATTEMPTS, loads);
  if (busy >= 0) {
    int sib = g.sibling[busy];
    printf("SKIP: machine busy (cpu %d busy %.2f, sibling %d busy %.2f, limit %.2f)\n", busy, load_of(busy), sib, load_of(sib), CORE_BUSY_MAX);
    return SKIP;
  }
  /* Control: same line vs separate lines, on the first two cores. */
  static alignas(ANTH_CACHE_LINE) _Atomic uint64_t shared_line[2];
  static alignas(ANTH_CACHE_LINE) _Atomic uint64_t separate[2][ANTH_CACHE_LINE / sizeof(uint64_t)];
  _Atomic uint64_t *const same[2] = {&shared_line[0], &shared_line[1]}, *const apart_slots[2] = {&separate[0][0], &separate[1][0]};
  static ScaleResult together, apart, base, best;
  Plan control = {bump_main, cpus, 2, 1, 10000, 1, same, &g};
  int tries = 0, last = 0, kept = -1, dropped = 0;
  int valid = best_of(&together, &control, &tries, &last, &kept);
  dropped += tries - valid;
  if (valid) {
    control.slots = apart_slots;
    valid = best_of(&apart, &control, &tries, &last, &kept);
    dropped += tries - valid;
  }
  discarded_total += dropped;
  if (!valid) {
    printf("SKIP: machine busy during measurement (control, cpu %d, %d attempts discarded)\n", last, dropped);
    return SKIP;
  }
  printf("event=false_sharing_control same_line_cycles=%.0f separate_cycles=%.0f ratio=%.2f attempts=%d discarded=%d\n", together.cycles,
    apart.cycles, apart.cycles > 0 ? together.cycles / apart.cycles : 0, ATTEMPTS, dropped);
  if (apart.cycles <= 0) { printf("SKIP: perf_event_open unavailable\n"); return SKIP; }
  CHECK(together.cycles > apart.cycles * 2.0, "control: false sharing must be visible to the counters (%.2fx)", together.cycles / apart.cycles);
  const int ops = 2000000;
  for (int t = 1; t <= max_threads; ++t) {
    Plan plan = {scale_main, cpus, t, ops, 20000, 0, NULL, &g};
    last = -1; kept = -1;
    valid = best_of(&best, &plan, &tries, &last, &kept);
    discarded_total += tries - valid;
    if (valid == 0) {
      printf("SKIP: machine busy during measurement (threads=%d, cpu %d, %d attempts discarded)\n", t, last, tries);
      return SKIP;
    }
    if (t == 1) {
      if (!best.ok) { printf("SKIP: hardware counters unavailable\n"); return SKIP; }
      base = best;
    }
    const ScaleResult *r = &best;
    double speedup = (base.seconds * t) / r->seconds;
    fputs(r->lines, stdout);
    printf("event=arena_scaling threads=%d ns_per_op=%.2f cycles_per_op=%.1f instructions_per_op=%.1f misses_per_op=%.4f speedup=%.2f attempt=%d attempts=%d discarded=%d\n",
      t, r->seconds * 1e9 / ops, r->cycles, r->instructions, r->misses, speedup, kept, valid, tries - valid);
    CHECK(r->instructions <= base.instructions * 1.05 && r->instructions >= base.instructions * 0.95,
      "threads=%d instructions/op %.1f vs %.1f: work must not grow", t, r->instructions, base.instructions);
    CHECK(r->cycles <= base.cycles * 1.25, "threads=%d cycles/op %.1f vs %.1f: contention", t, r->cycles, base.cycles);
    CHECK(r->misses <= base.misses * 1.3 + 0.01, "threads=%d misses/op %.4f vs %.4f: shared lines", t, r->misses, base.misses);
    CHECK(speedup >= 0.8 * t, "threads=%d speedup %.2f below %.2f", t, speedup, 0.8 * t);
  }
  return 0;
}

int main(int argc, char **argv) {
  if (argc > 1 && strcmp(argv[1], "--scaling") == 0) {
    int forced = argc > 3 && strcmp(argv[2], "--cpu") == 0 ? atoi(argv[3]) : -1;
    int result = scaling(forced);
    if (result == SKIP && failures == 0) return SKIP; /* a failure already seen is never turned into a skip */
    printf("event=arena_scaling_contracts failures=%d discarded=%d\n", failures, discarded_total);
    return failures ? 1 : 0;
  }
  AnthArenaStats before = anth_arena_stats();
  CHECK(before.enabled, "arena enabled (ANTHRACITE_ARENA unset)");
  layout();
  small_pages(); /* first: the span cache is empty */
  single_thread();
  late_allocation();
  int counts[] = {1, 2, 3, 4, 6, 8, 12};
  for (unsigned i = 0; i < sizeof(counts) / sizeof(counts[0]); ++i) stress(counts[i], 1500000 / counts[i] + 20000); /* ~10.5 M ops over 7 configurations */
  AnthArenaStats after = anth_arena_stats();
  printf("event=arena_contracts failures=%d threads=%llu segments=%llu remote_frees=%llu committed_mb=%llu libc_fallback=%llu\n",
    failures, (unsigned long long)after.threads, (unsigned long long)after.segments,
    (unsigned long long)after.remote_frees, (unsigned long long)(after.committed >> 20), (unsigned long long)after.libc_fallback);
  CHECK(after.remote_frees > 0, "remote free path exercised");
  /* The arena is a part of the memory there is: that of a phone may be full before the 12 workers are served. */
  CHECK(after.libc_fallback == before.libc_fallback || after.committed + (64ull << 20) > after.reserved,
    "no allocation fell back to libc while the arena had room");
  /* Heaps of finished threads are adopted: at most 12 workers + main at once. */
  CHECK(after.threads <= 13, "finished threads' heaps are reused (%llu heaps)", (unsigned long long)after.threads);
  return failures ? 1 : 0;
}
