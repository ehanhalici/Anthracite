(* Per-thread statistics rows, phase timers and Buf accounting (see
   thread_stats.sats). Pure ATS2 over the root cells of kernel.cats: every row
   and word index below is a static natural number bounded by the row table,
   so the macros are only reached with in-range indexes. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
(* + - * / % on llint below prove that the result fits 64 bits (arith64_strict), the phase timer's
   elapsed time and total included: its mark is an Instant (PerfMark, core_runtime/performance.sats). *)
#include "foundation/arith64_strict.hats"
#include "foundation/saturating.hats"
staload "airlock.sats"
staload "foundation/instant.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/kernel/thread_stats.sats"
staload "core_runtime/kernel/arena.sats"

%{^
#include "core_runtime/kernel/kernel.cats"
ANTH_KERNEL_STATS_ROOTS()
%}

(* Row layout: counters [0, PERF_COUNTER_COUNT), then live bytes, allocs, frees
   (words 29-31, written by the row's own thread only), then on the row's
   fifth cache line, alone, the bytes of this thread's blocks freed by other
   threads (the only word other threads write; kernel.cats asserts the layout).
   A thread's live bytes are WORD_LIVE - WORD_REMOTE, so the owner's hot path
   is a plain load and store: no locked instruction. *)
#define WORD_LIVE 29
#define WORD_ALLOCS 30
#define WORD_FREES 31
#define WORD_REMOTE 32
#define SHARED_SLOT 127
#define PHASE_TOTAL 0
#define PHASE_CALLS 1
#define PHASE_MAX 2
(* A statistics word is read within COUNT64_MAX either way (clamp: a word is a count, or the live
   bytes, the counts' difference; foundation/arith64_strict.hats), so the sum of all 128 rows, and
   the difference of two such sums, still fits 64 bits. *)
typedef StatWord = [v:int | ~COUNT64_MAX <= v; v <= COUNT64_MAX] llint(v)
(* The bound of one step added to a word: an int amount, or a uint amount in two halves. *)
stadef STAT_STEP = 281474976710656
typedef StatStep = [v:int | ~STAT_STEP <= v; v <= STAT_STEP] llint(v)

extern fun k_stats_load{s,k:nat | s < STATS_SLOTS; k < STATS_WORDS}(
    s: int s,
    k: int k
):<!ref> I64 = "mac#anth_k_stats_load"
extern fun k_stats_store{s,k:nat | s < STATS_SLOTS; k < STATS_WORDS}(
    s: int s,
    k: int k,
    v: llint
):<!wrt> void = "mac#anth_k_stats_store"
extern fun k_stats_fetch_add{s,k:nat | s < STATS_SLOTS; k < STATS_WORDS}(
    s: int s,
    k: int k,
    v: llint
):<!wrt> void = "mac#anth_k_stats_fetch_add"
(* The claim counter is an atomic fetch_add cell: nothing bounds it but its C int width. *)
extern fun k_stats_claim():<!wrt> I32 = "mac#anth_k_stats_claim"
extern fun k_stats_claimed():<!ref> I32 = "mac#anth_k_stats_claimed"
extern fun k_main_claim():<!wrt> bool = "mac#anth_k_main_claim"
extern fun k_perf_enabled():<!ref> int = "mac#anth_k_perf_enabled"
extern fun k_perf_set_enabled(v: int):<!wrt> void = "mac#anth_k_perf_set_enabled"
extern fun k_sample_tag_set(v: int):<!wrt> void = "mac#anth_k_sample_tag_set"
(* The phase table: total nanoseconds, calls and longest nanoseconds of each phase, every word
   written only as a Count64 (below) and read back as one (tools/lint/tcb.toml,
   c_cells_hold_their_writes). *)
extern fun k_phase_load{t,p:nat | t < 3; p < PHASE_SLOTS}(
    t: int t,
    p: int p
):<!ref> Count64 = "mac#anth_k_phase_load"
extern fun k_phase_store{t,p:nat | t < 3; p < PHASE_SLOTS}(
    t: int t,
    p: int p,
    v: Count64
):<!wrt> void = "mac#anth_k_phase_store"
(* Thread-local cells written only here: the row + 1 (0: none yet) and the main-thread answer (0
   unknown, 1 main, 2 other). A read gives back the type of the writes (tools/lint/tcb.toml,
   c_cells_hold_their_writes). *)
extern fun k_tls_stats_slot():<!ref> natLte(STATS_SLOTS) = "mac#anth_k_tls_stats_slot"
extern fun k_tls_stats_set_slot(
    v: natLte(STATS_SLOTS)
):<!wrt> void = "mac#anth_k_tls_stats_set_slot"
extern fun k_tls_is_main():<!ref> natLte(2) = "mac#anth_k_tls_is_main"
extern fun k_tls_set_is_main(v: natLte(2)):<!wrt> void = "mac#anth_k_tls_set_is_main"
extern fun k_clock_ns():<!ref> I64 = "mac#anth_k_clock_ns"

fn to_ull(x: llint):<> ullint =
    if x > 0LL then
        g0int2uint_llint_ullint(x)
    else
        g0int2uint_llint_ullint(0LL)

(* A statistics word as read: within COUNT64_MAX on either side (clamp, see StatWord). *)
fn stat_word(v: I64):<> StatWord =
    if v > COUNT64_MAX_VALUE then
        COUNT64_MAX_VALUE
    else if v < 0LL - COUNT64_MAX_VALUE then
        0LL - COUNT64_MAX_VALUE
    else
        v

(* A uint amount as a step: its high and low 16 bits, each a natural int, joined in 64 bits. *)
fn uint_step(amount: uint):<> StatStep = let
    val high = llint_of_any_int(g0uint2int_uint_int(g0uint_lsr_uint(amount, 16)))
    val low = llint_of_any_int(g0uint2int_uint_int(g0uint_land_uint(amount, 65535u)))
in
    high * 65536LL + low
end

(* The monotonic clock as an Instant (clamp: below 0 is 0 and past INSTANT_MAX, 146 years of
   uptime, INSTANT_MAX; the clock reaches neither). *)
implement kernel_clock_now() = let
    val t = k_clock_ns()
in
    if t < 0LL then
        0LL
    else if t > 4611686018427387904LL then
        4611686018427387904LL
    else
        t
end

(* ---- rows ---- *)
fn clamp_slot(i: I32):<> stats_slot =
    if i < 0 then
        SHARED_SLOT
    else if i < STATS_SLOTS then
        i
    else
        SHARED_SLOT

(* Threads beyond the table share the last row; only that row needs atomic
   read-modify-write, every other row has a single writer. *)
fn claim_slot():<!ntm,!ref,!wrt> stats_slot = let
    val s = clamp_slot(k_stats_claim())
    val () = k_tls_stats_set_slot(s + 1)
    val () = arena_set_owner_slot(s + 1)
in
    s
end

implement thread_stats_slot() = let
    val v = k_tls_stats_slot()
in
    if v < 1 then claim_slot() else v - 1
end

implement thread_stats_claimed() = let
    val n = k_stats_claimed()
in
    if n >= 0 then
        (if n <= STATS_SLOTS then n else STATS_SLOTS)
    else
        0
end

fn row_add{k:nat | k < STATS_WORDS}(s: stats_slot, k: int k, v: StatStep):<!ref,!wrt> void =
    if s = SHARED_SLOT then
        k_stats_fetch_add(s, k, v)
    else
        k_stats_store(s, k, stat_word(k_stats_load(s, k)) + v)

(* Each row's word read within COUNT64_MAX, so i rows sum to at most i * COUNT64_MAX. *)
typedef StatSum(i:int) = [a:int | ~(i * COUNT64_MAX) <= a; a <= i * COUNT64_MAX] llint(a)

fun sum_rows{k:nat | k < STATS_WORDS}{i,n:nat | i <= n; n <= STATS_SLOTS} .<n-i>. (
    k: int k,
    i: int i,
    n: int n,
    acc: StatSum(i)
):<!ref> StatSum(n) =
    if i < n then
        sum_rows(k, i + 1, n, acc + stat_word(k_stats_load(i, k)))
    else
        acc

fun clear_row{s:nat | s < STATS_SLOTS}{k:nat | k <= WORD_LIVE} .<WORD_LIVE-k>. (
    s: int s,
    k: int k
):<!wrt> void =
    if k < WORD_LIVE then let
        val () = k_stats_store(s, k, 0LL)
    in
        clear_row(s, k + 1)
    end else
        ()

fun clear_rows{i,n:nat | i <= n; n <= STATS_SLOTS} .<n-i>. (i: int i, n: int n):<!wrt> void =
    if i < n then let
        val () = clear_row(i, 0)
    in
        clear_rows(i + 1, n)
    end else
        ()

(* ---- main thread ---- *)
implement thread_is_main() = let
    val known = k_tls_is_main()
in
    if known = 1 then
        true
    else if known = 2 then
        false
    else let
        val main = k_main_claim()
        val () = k_tls_set_is_main(if main then 1 else 2)
    in
        main
    end
end

(* ---- counters ---- *)
fn perf_on():<!ref> bool = k_perf_enabled() <> 0

implement performance_enable(enabled) = k_perf_set_enabled(if enabled <> 0 then 1 else 0)

(* The counter a key names; ~1 for a key that names none. *)
fn counter_ix(key: int):<> [k:int | ~1 <= k; k < WORD_LIVE] int(k) = let
    val k = int_of_llint(llint_of_any_int(key))
in
    if k < 0 then
        ~1
    else if k >= PERF_COUNTER_COUNT then
        ~1
    else
        k
end

implement performance_note(key, amount) =
    if not(perf_on()) then
        ()
    else if amount <= 0 then
        ()
    else let
        val k = counter_ix(key)
    in
        if k < 0 then
            ()
        else
            row_add(thread_stats_slot(), k, llint_of_any_int(amount))
    end

implement performance_note_total(key, amount) =
    if not(perf_on()) then
        ()
    else if amount = 0u then
        ()
    else let
        val k = counter_ix(key)
    in
        if k < 0 then
            ()
        else
            row_add(thread_stats_slot(), k, uint_step(amount))
    end

implement performance_sum(key) = let
    val k = counter_ix(key)
in
    if k < 0 then
        to_ull(0LL)
    else
        to_ull(sum_rows(k, 0, thread_stats_claimed(), 0LL))
end

implement performance_value(key) = performance_sum(key)

implement performance_here(key) = let
    val k = counter_ix(key)
    val s = thread_stats_slot()
in
    if k < 0 then
        0
    else let
        val v = stat_word(k_stats_load(s, k))
    in
        if v < 0LL then
            0
        else if v > 2147483647LL then
            2147483647 (* clamp: a thread's own count past the int range *)
        else
            int_of_llint(v)
    end
end

(* ---- phases (main thread only; other threads' calls are ignored) ---- *)
fun clear_phases{p:nat | p <= PHASE_SLOTS} .<PHASE_SLOTS-p>. (p: int p):<!wrt> void =
    if p < PHASE_SLOTS then let
        val () = k_phase_store(PHASE_TOTAL, p, 0LL)
        val () = k_phase_store(PHASE_CALLS, p, 0LL)
        val () = k_phase_store(PHASE_MAX, p, 0LL)
    in
        clear_phases(p + 1)
    end else
        ()

implement performance_reset() = let
    val () = clear_rows(0, thread_stats_claimed())
in
    clear_phases(0)
end

(* A phase's time from mark t0 to now, held at COUNT64_MAX (clamp: 208 days of one phase, which no
   session reaches), as its total and longest time are (count64_add). *)
fn phase_elapsed(t0: PerfMark, now: Instant):<> Count64 =
    if now > t0 then count64_of(now - t0) else 0LL

fn phase_record{p:nat | p < PHASE_SLOTS}(
    p: int p,
    t0: PerfMark,
    now: Instant
):<!ref,!wrt> void = let
    val elapsed = phase_elapsed(t0, now)
    val () = k_phase_store(PHASE_TOTAL, p, count64_add(k_phase_load(PHASE_TOTAL, p), elapsed))
    val () = k_phase_store(PHASE_CALLS, p, count64_add(k_phase_load(PHASE_CALLS, p), 1LL))
in
    if elapsed > k_phase_load(PHASE_MAX, p) then
        k_phase_store(PHASE_MAX, p, elapsed)
    else
        ()
end

implement performance_mark() =
    if not(perf_on()) then
        0LL
    else if thread_is_main() then
        kernel_clock_now()
    else
        0LL

(* The phase a number names; ~1 for a number that names none. *)
fn phase_ix(phase: int):<> [p:int | ~1 <= p; p < PHASE_SLOTS] int(p) = let
    val p = int_of_llint(llint_of_any_int(phase))
in
    if p < 0 then
        ~1
    else if p >= PERF_PHASE_COUNT then
        ~1
    else
        p
end

implement performance_mark_end(phase, t0) =
    if not(perf_on()) then
        ()
    else if t0 <= 0LL then
        ()
    else let
        val p = phase_ix(phase)
    in
        if p < 0 then
            ()
        else if thread_is_main() then
            phase_record(p, t0, kernel_clock_now())
        else
            ()
    end

fn phase_word{t:nat | t < 3}(t: int t, phase: int):<!ref> ullint = let
    val p = phase_ix(phase)
in
    if p < 0 then
        to_ull(0LL)
    else
        to_ull(k_phase_load(t, p))
end

implement performance_phase_total(phase) = phase_word(PHASE_TOTAL, phase)

implement performance_phase_count(phase) = phase_word(PHASE_CALLS, phase)

implement performance_phase_max(phase) = phase_word(PHASE_MAX, phase)

implement performance_set_sample_tag(tag) = k_sample_tag_set(tag)

(* ---- Buf accounting ---- *)
implement thread_stats_alloc(n) = let
    val s = thread_stats_slot()
    val () = row_add(s, WORD_ALLOCS, 1LL)
    val () = row_add(s, WORD_LIVE, llint_of_any_int(n))
    val () = performance_note(PERF_ALLOC_CALLS, 1)
in
    performance_note(PERF_ALLOC_BYTES, n)
end

(* The owner row is the arena's record for the block just freed (slot + 1 of
   another thread), or the calling thread's own row (tag 0: own block, or
   memory outside the arena). *)
fn owner_slot(self: stats_slot):<!ref> stats_slot = let
    val tag = arena_freed_slot()
in
    if tag < 1 then self else tag - 1
end

(* n bytes back to the owner of the block just freed: its own row, or the remote word of
   another thread's row. *)
fn live_release(s: stats_slot, n: int):<!ref,!wrt> void = let
    val owner = owner_slot(s)
    val bytes = llint_of_any_int(n)
in
    if owner = s then
        row_add(s, WORD_LIVE, 0LL - bytes)
    else
        k_stats_fetch_add(owner, WORD_REMOTE, bytes)
end

implement thread_stats_freed(n) = let
    val s = thread_stats_slot()
    val () = row_add(s, WORD_FREES, 1LL)
in
    live_release(s, n)
end

implement thread_stats_release(n) = live_release(thread_stats_slot(), n)

fn row_live(s: stats_slot):<!ref> StatSum(2) =
    stat_word(k_stats_load(s, WORD_LIVE)) - stat_word(k_stats_load(s, WORD_REMOTE))

(* clamp: live bytes past the int range read as its end (they were cut to 32 bits before). *)
implement thread_stats_live() = i32_clamped(row_live(thread_stats_slot()))

implement thread_stats_live_total() = let
    val n = thread_stats_claimed()
in
    sum_rows(WORD_LIVE, 0, n, 0LL) - sum_rows(WORD_REMOTE, 0, n, 0LL)
end
