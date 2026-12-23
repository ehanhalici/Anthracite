/* Concurrency stress contracts of the runtime kernel (ctest label tsan).
 *
 *   kernel_stress_contracts <mode>
 *
 * ATS2 types cannot express data races between the worker pool, the arena,
 * the result rings, the statistics rows and the main thread, so these modes
 * hammer them from several threads and check exact counts and checksums at
 * the end. They are meant to run under ThreadSanitizer too
 * (cmake -B build-tsan -DANTHRACITE_TSAN=ON, docs/skill.md). Threads can only
 * be created from C, which is why this is a C test next to arena_contracts.c.
 * The pool is a process singleton, so every mode is its own process.
 *
 *   pool   pool start race (N threads ask for the pool at once),
 *          then 4000 jobs through 4 jittered workers with cross-thread
 *          arena frees, per-worker counters and an observer thread.
 *   ring   one worker, a result ring that fills up (push_result spins), the
 *          worker must stay blocked, then drains and finishes the work.
 *   wake   one worker, one job at a time: it goes to sleep between two jobs, and
 *          the next is sent at once (into its way to sleep) or a random while
 *          later (into its sleep). A lost wake leaves a job unanswered.
 *   wake_jitter   the same with random delays before the jobs.
 *   arena  arena start race, thread churn (heaps abandoned and
 *          adopted), blocks handed between threads through a shared mailbox
 *          and freed by another thread, Buf accounting balanced at the end.
 *   handover   a thread ends (its heap is abandoned) while two others free its
 *          blocks, and the next thread adopts the heap: no block may be lost.
 *   stats  160 threads (more than the 128 statistics rows, so the shared row
 *          is used) counting while a reader sums; the sum is exact.
 *
 * Exit 0 ok, 1 failed, 77 skipped (no worker could be started here). */
#define _GNU_SOURCE
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include "core_runtime/performance_ids.h"

/* ATS2 kernel (core_runtime/kernel/*.dats). Booleans are read through & 0xff. */
void *anth_arena_malloc(size_t size);
void anth_arena_free(void *ptr);
long long anth_arena_stat(int field);
int anth_workers_ensure(void);
int anth_workers_configure(int size, int jitter, int counters, int wrap, int search);
int anth_workers_count(void);
int anth_workers_has_room(int worker);
int anth_workers_queued(int worker);
int anth_workers_has_result(int worker, int kind);
void *anth_workers_submit(int worker, int kind, void *job, void *sent);
void *anth_workers_take(int worker, int kind, void *none);
long long anth_workers_total(int field);
int anth_thread_is_main(void);
void anth_performance_enable(int enabled);
void anth_performance_note(int key, int amount);
unsigned long long anth_performance_value(int key);
void anth_mem_alloc(int n);
void anth_mem_freed(int n);
long long anth_stats_live_bytes(void);

#define SKIP 77
#define TRUTH(x) (((x) & 0xff) != 0)
#define RING_SLOTS 256
#define WALL_SECONDS 240

static _Atomic int failures;
#define CHECK(cond, ...) do { if (!(cond)) { atomic_fetch_add(&failures, 1); fprintf(stderr, "FAIL %s:%d ", __FILE__, __LINE__); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } } while (0)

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

typedef struct { pthread_t thread; int index; } Runner;
typedef void *(*Body)(void *);
static void spawn_all(Runner *runners, int n, Body body) {
  for (int i = 0; i < n; i++) {
    runners[i].index = i;
    if (pthread_create(&runners[i].thread, NULL, body, &runners[i]) != 0) { CHECK(0, "pthread_create %d", i); runners[i].index = -1; }
  }
}
static void join_all(Runner *runners, int n) {
  for (int i = 0; i < n; i++) if (runners[i].index >= 0) pthread_join(runners[i].thread, NULL);
}

/* Looks again and again, from a thread of its own, until told to stop. */
static void watch(_Atomic int *stop, void (*look)(void)) {
  while (!atomic_load(stop)) { look(); sched_yield(); }
}

/* ---- pool jobs ---------------------------------------------------------- */
typedef struct { uint64_t id; uint64_t pad[7]; } Job;
typedef struct { uint64_t id, sum; uint64_t pad[6]; } Result;

static uint64_t scratch_size(uint64_t id) { return 16 + id % 3000; }
static uint64_t expected_sum(uint64_t id) {
  uint64_t n = scratch_size(id), sum = 0;
  for (uint64_t i = 0; i < n; i++) sum += (id + i) & 0xff;
  return sum;
}

/* Strong definition of the pool's job runner (the kernel carries a weak one):
   runs on a worker thread, uses the arena from there, frees the job the main
   thread allocated and returns a result block the main thread will free. */
void *anth_worker_context_open(void) { return NULL; }
void *anth_worker_run(void *context, void *job) {
  (void)context;
  Job *j = (Job *)job;
  uint64_t id = j->id, n = scratch_size(id), sum = 0;
  unsigned char *scratch = anth_arena_malloc((size_t)n);
  for (uint64_t i = 0; i < n; i++) scratch[i] = (unsigned char)(id + i);
  for (uint64_t i = 0; i < n; i++) sum += scratch[i];
  anth_arena_free(scratch);
  anth_arena_free(j);
  anth_performance_note(PERF_AST_PARSES, 1);
  Result *r = anth_arena_malloc(sizeof *r);
  r->id = id; r->sum = sum;
  return r;
}

static unsigned char *seen_ids;
static uint64_t got, got_id_sum, deadline;
static int expect_drained_before_done;

static int take_all(int workers) {
  int taken = 0;
  for (int w = 0; w < workers; w++)
    for (int kind = 0; kind < 2; kind++)
      while (TRUTH(anth_workers_has_result(w, kind))) {
        Result *r = anth_workers_take(w, kind, NULL);
        CHECK(r != NULL, "null result");
        if (r == NULL) return taken;
        CHECK(r->sum == expected_sum(r->id), "checksum job %llu", (unsigned long long)r->id);
        CHECK(!seen_ids[r->id], "job %llu delivered twice", (unsigned long long)r->id);
        seen_ids[r->id] = 1;
        got++; got_id_sum += r->id; taken++;
        anth_arena_free(r);
      }
  return taken;
}

/* Sends ids [first, last) round robin (kind alternates unless only_kind >= 0)
   and drains every result ring until all of them came back. */
static void drive(int workers, uint64_t first, uint64_t last, int only_kind, int drain) {
  uint64_t next = first, sent = 0;
  while ((next < last || (drain && got < last)) && now_ns() < deadline) {
    int progressed = 0;
    for (int w = 0; w < workers && next < last; w++)
      if (TRUTH(anth_workers_has_room(w))) {
        Job *j = anth_arena_malloc(sizeof *j);
        j->id = next;
        void *back = anth_workers_submit(w, only_kind >= 0 ? only_kind : (int)(next & 1), j, NULL);
        CHECK(back == NULL, "job %llu refused by a ring with room", (unsigned long long)next);
        if (back != NULL) { anth_arena_free(back); return; }
        next++; sent++; progressed = 1;
      }
    if (drain && take_all(workers) > 0) progressed = 1;
    if (!progressed) sched_yield();
    else if (!drain && next >= last) break;
  }
  CHECK(next == last, "only %llu of %llu jobs sent before the deadline", (unsigned long long)(next - first), (unsigned long long)(last - first));
}

/* Waits until done(arg) holds, at most wait_ns; whether it holds. */
static int poll_until(int (*done)(uint64_t), uint64_t arg, uint64_t wait_ns) {
  uint64_t until = now_ns() + wait_ns;
  while (!done(arg) && now_ns() < until) sched_yield();
  return done(arg);
}
static int jobs_counted(uint64_t total) { return (uint64_t)anth_workers_total(0) >= total; }
static int queue_down_to(uint64_t depth) { return anth_workers_queued(0) <= (int)depth; }

static void verify_totals(uint64_t total) {
  CHECK(got == total, "got %llu results, expected %llu", (unsigned long long)got, (unsigned long long)total);
  CHECK(got_id_sum == total * (total - 1) / 2, "id sum %llu", (unsigned long long)got_id_sum);
  for (uint64_t i = 0; i < total; i++) if (!seen_ids[i]) { CHECK(0, "job %llu never returned", (unsigned long long)i); break; }
  CHECK(anth_performance_value(PERF_AST_PARSES) == total, "counter %llu != %llu",
        (unsigned long long)anth_performance_value(PERF_AST_PARSES), (unsigned long long)total);
  /* STAT_JOBS is bumped after the result is pushed: wait for the last bumps. */
  (void)poll_until(jobs_counted, total, 10000000000ull);
  CHECK((uint64_t)anth_workers_total(0) == total, "pool jobs total %lld != %llu", anth_workers_total(0), (unsigned long long)total);
}

/* ---- mode pool ---------------------------------------------------------- */
#define RACERS 8
static pthread_barrier_t start_gate;
static _Atomic int racer_counts[RACERS];
static void *racer_body(void *arg) {
  Runner *r = arg;
  pthread_barrier_wait(&start_gate);
  racer_counts[r->index] = anth_workers_ensure();
  return NULL;
}
static _Atomic int observer_stop;
static _Atomic long long observer_last;
static void observe_pool(void) {
  long long last = atomic_load(&observer_last), v = anth_workers_total(0);
  CHECK(v >= last, "jobs total went backwards %lld -> %lld", last, v);
  atomic_store(&observer_last, v);
  (void)anth_workers_count();
  (void)anth_workers_total(1);
}
static void *observer_body(void *arg) { (void)arg; watch(&observer_stop, observe_pool); return NULL; }

static int mode_pool(void) {
  anth_workers_configure(4, 1, 0, 1, 1);
  const uint64_t total = 4000;
  seen_ids = calloc((size_t)total, 1);
  deadline = now_ns() + (uint64_t)WALL_SECONDS * 1000000000ull;
  anth_performance_enable(1);
  CHECK(TRUTH(anth_thread_is_main()), "the first thread to ask must be the main thread");
  Runner racers[RACERS];
  pthread_barrier_init(&start_gate, NULL, RACERS + 1);
  spawn_all(racers, RACERS, racer_body);
  pthread_barrier_wait(&start_gate);
  int main_count = anth_workers_ensure();
  join_all(racers, RACERS);
  if (main_count <= 0) { fprintf(stderr, "event=kernel_stress status=skipped reason=no_workers\n"); return SKIP; }
  for (int i = 0; i < RACERS; i++) CHECK(racer_counts[i] == main_count, "racer %d saw %d workers, main %d", i, racer_counts[i], main_count);
  CHECK(anth_workers_count() == main_count, "worker count changed after start");
  Runner observer;
  spawn_all(&observer, 1, observer_body);
  drive(main_count, 0, total, -1, 1);
  atomic_store(&observer_stop, 1);
  join_all(&observer, 1);
  verify_totals(total);
  for (int w = 0; w < main_count; w++) CHECK(anth_workers_queued(w) == 0, "worker %d still has queued jobs", w);
  free(seen_ids);
  return 0;
}

/* ---- mode ring ---------------------------------------------------------- */
static int mode_ring(void) {
  anth_workers_configure(1, 0, 0, 1, 1);
  const uint64_t total = 3000, hold = 500;
  seen_ids = calloc((size_t)total, 1);
  deadline = now_ns() + (uint64_t)WALL_SECONDS * 1000000000ull;
  anth_performance_enable(1);
  (void)anth_thread_is_main();
  if (anth_workers_ensure() != 1) { fprintf(stderr, "event=kernel_stress status=skipped reason=no_worker\n"); return SKIP; }
  /* Phase 1: kind 0 only, nobody takes. The worker fills the 256-slot result
     ring, claims one more job and spins in push_result on its result. */
  drive(1, 0, hold, 0, 0);
  const int blocked_queue = (int)(hold - RING_SLOTS - 1);
  (void)poll_until(queue_down_to, (uint64_t)blocked_queue, 30000000000ull);
  CHECK(anth_workers_queued(0) == blocked_queue, "queue %d, expected %d (worker should block on a full ring)", anth_workers_queued(0), blocked_queue);
  usleep(100000);
  CHECK(anth_workers_queued(0) == blocked_queue, "worker moved on although its result ring is full");
  CHECK(TRUTH(anth_workers_has_result(0, 0)), "no result in the full ring");
  CHECK(!TRUTH(anth_workers_has_result(0, 1)), "result in the wrong ring");
  /* Phase 2: drain; the spinning push completes and the rest flows. */
  drive(1, hold, total, -1, 1);
  verify_totals(total);
  CHECK(anth_workers_queued(0) == 0, "jobs left in the ring");
  free(seen_ids);
  return 0;
}

/* ---- mode wake ---------------------------------------------------------- */
static int mode_wake(int jitter) {
  anth_workers_configure(1, jitter, 0, 1, 1);
  const uint64_t total = jitter ? 6000 : 100000;
  seen_ids = calloc((size_t)total, 1);
  deadline = now_ns() + 120000000000ull;
  anth_performance_enable(1);
  (void)anth_thread_is_main();
  if (anth_workers_ensure() != 1) { fprintf(stderr, "event=kernel_stress status=skipped reason=no_worker\n"); return SKIP; }
  static volatile unsigned char sink;
  static unsigned char delay[65536];
  uint64_t rng = 0x5EED;
  /* The result of job id is taken before job id + 1 is sent, so the ring is empty in between and
     the worker is on its way to sleep or asleep. */
  for (uint64_t id = 0; id < total && got == id; id++) {
    uint64_t pick = mix(&rng);
    /* asleep for a while, or 0..2 us later in fine steps: across the worker's way to sleep */
    if (pick % 64 == 0) usleep((useconds_t)((pick >> 8) % 200));
    else memset(delay, (int)pick & 0xff, (size_t)((pick >> 8) % sizeof delay));
    sink = delay[pick % sizeof delay];
    drive(1, id, id + 1, -1, 1);
  }
  (void)sink;
  verify_totals(total);
  free(seen_ids);
  return 0;
}

/* ---- mode arena --------------------------------------------------------- */
#define ARENA_THREADS 8
#define ARENA_ROUNDS 6
#define ARENA_OPS 20000
#define MAILBOX 2048
typedef struct { uint64_t size; uint64_t canary; } BlockHead;
static _Atomic(void *) mailbox[MAILBOX];
static pthread_barrier_t arena_gate;
static _Atomic int monitor_stop;

static size_t arena_size(uint64_t *rng) {
  uint64_t r = mix(rng);
  unsigned roll = (unsigned)(r % 1000);
  if (roll < 750) return sizeof(BlockHead) + 4 + (size_t)((r >> 10) % 300);
  if (roll < 980) return sizeof(BlockHead) + 301 + (size_t)((r >> 10) % 9000);
  if (roll < 998) return sizeof(BlockHead) + 9301 + (size_t)((r >> 10) % 40000);
  return sizeof(BlockHead) + 65536 + (size_t)((r >> 10) % (300u << 10));
}
static void *arena_make(uint64_t *rng, uint64_t tag) {
  size_t n = arena_size(rng);
  BlockHead *h = anth_arena_malloc(n);
  CHECK(h != NULL, "arena returned NULL for %zu", n);
  if (h == NULL) return NULL;
  anth_mem_alloc((int)n);
  h->size = n; h->canary = tag;
  unsigned char *b = (unsigned char *)(h + 1);
  size_t body = n - sizeof *h;
  b[0] = (unsigned char)tag; b[body - 1] = (unsigned char)(tag >> 3);
  b[body / 2] = (unsigned char)(tag >> 5);
  return h;
}
static void arena_drop(void *p) {
  if (p == NULL) return;
  BlockHead *h = p;
  size_t n = (size_t)h->size;
  unsigned char *b = (unsigned char *)(h + 1);
  size_t body = n - sizeof *h;
  uint64_t tag = h->canary;
  CHECK(b[0] == (unsigned char)tag && b[body - 1] == (unsigned char)(tag >> 3), "block of %zu bytes was corrupted", n);
  CHECK(b[body / 2] == (unsigned char)(tag >> 5), "block middle corrupted");
  anth_arena_free(p);
  anth_mem_freed((int)n);
}
static void *arena_body(void *arg) {
  Runner *r = arg;
  pthread_barrier_wait(&arena_gate); /* first arena use of every thread is simultaneous */
  uint64_t rng = 0x1234567ull * (uint64_t)(r->index + 1) + (uint64_t)now_ns();
  void *own[16] = {0};
  for (int i = 0; i < ARENA_OPS; i++) {
    uint64_t pick = mix(&rng);
    void *fresh = arena_make(&rng, pick);
    if (pick % 4 == 0) {
      /* own list: freed by this thread */
      int k = (int)((pick >> 8) % 16);
      arena_drop(own[k]); own[k] = fresh;
    } else {
      /* handed over: whoever swaps it out frees it, usually another thread */
      void *old = atomic_exchange(&mailbox[(pick >> 8) % MAILBOX], fresh);
      arena_drop(old);
    }
  }
  for (int k = 0; k < 16; k++) arena_drop(own[k]);
  return NULL; /* the thread ends: its heap is abandoned and adopted by the next thread */
}
static void monitor_arena(void) {
  (void)anth_stats_live_bytes();
  for (int f = 0; f < 7; f++) (void)anth_arena_stat(f);
}
static void *monitor_body(void *arg) { (void)arg; watch(&monitor_stop, monitor_arena); return NULL; }
static void empty_mailbox(void (*drop)(void *)) {
  for (int i = 0; i < MAILBOX; i++) drop(atomic_exchange(&mailbox[i], NULL));
}
static int mode_arena(void) {
  deadline = now_ns() + (uint64_t)WALL_SECONDS * 1000000000ull;
  long long baseline = anth_stats_live_bytes();
  Runner monitor;
  spawn_all(&monitor, 1, monitor_body);
  for (int round = 0; round < ARENA_ROUNDS; round++) {
    Runner runners[ARENA_THREADS];
    pthread_barrier_init(&arena_gate, NULL, ARENA_THREADS);
    spawn_all(runners, ARENA_THREADS, arena_body);
    join_all(runners, ARENA_THREADS);
    pthread_barrier_destroy(&arena_gate);
    CHECK(now_ns() < deadline, "arena rounds exceeded the wall time");
  }
  empty_mailbox(arena_drop);
  atomic_store(&monitor_stop, 1);
  join_all(&monitor, 1);
  CHECK(anth_stats_live_bytes() == baseline, "live bytes %lld, expected %lld", anth_stats_live_bytes(), baseline);
  CHECK(anth_arena_stat(5) == 0, "%lld allocations fell back to libc", anth_arena_stat(5));
  CHECK(anth_arena_stat(4) > 0, "no cross-thread free happened");
  return 0;
}

/* ---- mode handover ------------------------------------------------------ */
#define HANDOVER_ROUNDS 300
#define HANDOVER_BYTES 2000
/* Fills the mailbox with blocks of one size class and ends: its heap is abandoned while two other
   threads free the blocks onto it. */
static void *handover_body(void *arg) {
  (void)arg;
  for (int i = 0; i < MAILBOX; i++) atomic_store(&mailbox[i], anth_arena_malloc(HANDOVER_BYTES));
  pthread_barrier_wait(&arena_gate);
  return NULL;
}
static void *freer_body(void *arg) {
  (void)arg;
  pthread_barrier_wait(&arena_gate);
  empty_mailbox(anth_arena_free);
  return NULL;
}
/* Every round needs the same number of blocks, all of them freed before the next one starts, and
   adopts the heap of the round before: a remote list lost in a push, in a take or in the handover
   makes the heap ask for more segments. */
static int mode_handover(void) {
  pthread_barrier_init(&arena_gate, NULL, 3);
  long long settled = 0;
  for (int round = 0; round < HANDOVER_ROUNDS; round++) {
    Runner owner, freers[2];
    spawn_all(freers, 2, freer_body);
    spawn_all(&owner, 1, handover_body);
    join_all(freers, 2);
    join_all(&owner, 1);
    if (round == 1) settled = anth_arena_stat(2);
  }
  CHECK(settled > 0 && anth_arena_stat(2) == settled, "segments %lld, after two rounds %lld: freed blocks were lost", anth_arena_stat(2), settled);
  CHECK(anth_arena_stat(5) == 0, "%lld allocations fell back to libc", anth_arena_stat(5));
  return 0;
}

/* ---- mode stats --------------------------------------------------------- */
#define STAT_WAVES 8
#define STAT_PER_WAVE 20
#define STAT_NOTES 2000
static _Atomic int reader_stop;
static void *stats_body(void *arg) {
  (void)arg;
  for (int i = 0; i < STAT_NOTES; i++) {
    anth_performance_note(PERF_AST_PARSES, 1);
    if (i % 4 == 0) anth_performance_note(PERF_ALLOC_CALLS, 2);
  }
  return NULL;
}
static unsigned long long reader_last; /* the reader thread's */
static void read_counter(void) {
  unsigned long long v = anth_performance_value(PERF_AST_PARSES);
  CHECK(v >= reader_last, "counter went backwards %llu -> %llu", reader_last, v);
  reader_last = v;
}
static void *reader_body(void *arg) { (void)arg; watch(&reader_stop, read_counter); return NULL; }
static int mode_stats(void) {
  anth_performance_enable(1);
  (void)anth_thread_is_main();
  Runner reader;
  spawn_all(&reader, 1, reader_body);
  for (int wave = 0; wave < STAT_WAVES; wave++) {
    Runner runners[STAT_PER_WAVE];
    spawn_all(runners, STAT_PER_WAVE, stats_body);
    join_all(runners, STAT_PER_WAVE);
  }
  atomic_store(&reader_stop, 1);
  join_all(&reader, 1);
  unsigned long long threads = (unsigned long long)STAT_WAVES * STAT_PER_WAVE;
  CHECK(anth_performance_value(PERF_AST_PARSES) == threads * STAT_NOTES, "parses %llu, expected %llu",
        anth_performance_value(PERF_AST_PARSES), threads * STAT_NOTES);
  CHECK(anth_performance_value(PERF_ALLOC_CALLS) == threads * (STAT_NOTES / 4) * 2, "allocs %llu, expected %llu",
        anth_performance_value(PERF_ALLOC_CALLS), threads * (STAT_NOTES / 4) * 2);
  return 0;
}

int main(int argc, char **argv) {
  alarm(WALL_SECONDS + 60);
  const char *mode = argc > 1 ? argv[1] : "";
  int rc;
  if (strcmp(mode, "pool") == 0) rc = mode_pool();
  else if (strcmp(mode, "ring") == 0) rc = mode_ring();
  else if (strcmp(mode, "wake") == 0) rc = mode_wake(0);
  else if (strcmp(mode, "wake_jitter") == 0) rc = mode_wake(1);
  else if (strcmp(mode, "arena") == 0) rc = mode_arena();
  else if (strcmp(mode, "handover") == 0) rc = mode_handover();
  else if (strcmp(mode, "stats") == 0) rc = mode_stats();
  else { fprintf(stderr, "usage: kernel_stress_contracts pool|ring|wake|wake_jitter|arena|handover|stats\n"); return 2; }
  if (rc == SKIP) return SKIP;
  if (atomic_load(&failures) != 0) { fprintf(stderr, "event=kernel_stress mode=%s status=failed failures=%d\n", mode, atomic_load(&failures)); return 1; }
  fprintf(stderr, "event=kernel_stress mode=%s status=passed\n", mode);
  return rc;
}
