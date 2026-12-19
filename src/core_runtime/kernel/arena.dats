(* Arena allocator (see arena.sats), pure ATS2 over kernel.cats. Invariants:
   - A segment is 2 MB aligned; its header (first 64 KB page) names its kind,
     owner heap and page classes.
   - Only the owning thread touches a heap's free lists and bump offsets;
     other threads touch exactly its `remote` line.
   - Global state (reservation bump, commit lock, span cache) is touched only
     for a new 2 MB segment or a block above 32 KB.
   - Heap, class, segment, page and bucket indexes reaching a macro are static
     naturals below their table sizes; addresses read back from memory are
     validated (validate_small / seg_of) before they are trusted.
   No function here allocates: all values are flat. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "core_runtime/kernel/arena.sats"
staload "core_runtime/kernel/thread_stats.sats"
staload "core_runtime/performance.sats"

%{^
#define ANTH_KERNEL_ARENA_IMPL 1
#include "core_runtime/kernel/kernel.cats"
ANTH_KERNEL_ARENA_ROOTS()
%}

#define HEAPS 128
#define NCLASS 40
#define PAGES 32
#define BUCKETS 64
#define CLASS_INDEX 2049
#define SEGS_MAX 32768
#define SEG_SIZE 2097152L
#define PAGE_SIZE 65536L
#define SMALL_MAX 32768L
#define CLASS_NONE 255
#define SEG_SMALL 1
#define SEG_LARGE 2
#define SEG_MAGIC 1095652424
macdef INITIAL_COMMIT = ARENA_RESERVE_MIN
#define COMMIT_STEP 67108864L
macdef DEFAULT_RESERVE = ARENA_RESERVE_LIMIT

#define LOCK_COMMIT 0
#define LOCK_LARGE 1
#define LOCK_ABANDONED 2

typedef hid = natLt(HEAPS)
typedef cls = natLt(NCLASS)
typedef seg = natLt(SEGS_MAX)
typedef pg = natLt(PAGES)
typedef bucket = natLte(BUCKETS)
(* Unboxed results: ~1 is "none". *)
typedef maybe_hid = [i:int | i >= ~1; i < HEAPS] int i
typedef maybe_seg = [i:int | i >= ~1; i < SEGS_MAX] int i

(* How a span request is met: a cached span of exactly the size, or else the smallest bigger one. *)
datatype SpanFit =
      SpanExact
    | SpanAtLeast

(* What a heap statistic counts. *)
datatype HeapTally =
      TallySegments
    | TallyRemoteFrees

(* The invariants the arena checks on addresses and links it reads back from memory; a violated
   one is heap corruption, which no type can exclude. arena_fault_die is their one place. *)
datatype ArenaFault =
    | FaultCachedHeader
    | FaultCachedLink
    | FaultUnclassedPage
    | FaultSmallOutside
    | FaultSmallKind
    | FaultRemoteListEnds
    | FaultFreeLink
    | FaultPushRetryLimit
    | FaultFreeOutside
    | FaultFreeNoHeader
    | FaultFreeKind
    | FaultNoOwner

extern fun k_seg_reset(s: seg): void = "mac#anth_k_seg_reset"
extern fun k_seg_magic(s: seg): int = "mac#anth_k_seg_magic"
extern fun k_seg_set_magic(s: seg, v: int): void = "mac#anth_k_seg_set_magic"
extern fun k_seg_kind(s: seg): int = "mac#anth_k_seg_kind"
extern fun k_seg_set_kind(s: seg, v: int): void = "mac#anth_k_seg_set_kind"
extern fun k_seg_owner(s: seg): int = "mac#anth_k_seg_owner"
extern fun k_seg_set_owner(s: seg, v: int): void = "mac#anth_k_seg_set_owner"
extern fun k_seg_next(s: seg): int = "mac#anth_k_seg_next"
extern fun k_seg_set_next(s: seg, v: int): void = "mac#anth_k_seg_set_next"
extern fun k_seg_span(s: seg): lint = "mac#anth_k_seg_span"
extern fun k_seg_set_span(s: seg, v: lint): void = "mac#anth_k_seg_set_span"
extern fun k_seg_usable(s: seg): lint = "mac#anth_k_seg_usable"
extern fun k_seg_set_usable(s: seg, v: lint): void = "mac#anth_k_seg_set_usable"
extern fun k_seg_class(s: seg, p: pg): int = "mac#anth_k_seg_class"
extern fun k_seg_set_class(s: seg, p: pg, c: int): void = "mac#anth_k_seg_set_class"
extern fun k_heap_free(h: hid, c: cls): ptr = "mac#anth_k_heap_free"
extern fun k_heap_set_free(h: hid, c: cls, p: ptr): void = "mac#anth_k_heap_set_free"
extern fun k_heap_bump(h: hid, c: cls): lint = "mac#anth_k_heap_bump"
extern fun k_heap_set_bump(h: hid, c: cls, v: lint): void = "mac#anth_k_heap_set_bump"
extern fun k_heap_bump_end(h: hid, c: cls): lint = "mac#anth_k_heap_bump_end"
extern fun k_heap_set_bump_end(h: hid, c: cls, v: lint): void = "mac#anth_k_heap_set_bump_end"
extern fun k_heap_segment(h: hid): int = "mac#anth_k_heap_segment"
extern fun k_heap_set_segment(h: hid, v: int): void = "mac#anth_k_heap_set_segment"
extern fun k_heap_next_page(h: hid): int = "mac#anth_k_heap_next_page"
extern fun k_heap_set_next_page(h: hid, v: int): void = "mac#anth_k_heap_set_next_page"
extern fun k_heap_set_index(h: hid, v: int): void = "mac#anth_k_heap_set_index"
extern fun k_heap_remote_frees(h: hid): lint = "mac#anth_k_heap_remote_frees"
extern fun k_heap_set_remote_frees(h: hid, v: lint): void = "mac#anth_k_heap_set_remote_frees"
extern fun k_heap_segments(h: hid): lint = "mac#anth_k_heap_segments"
extern fun k_heap_set_segments(h: hid, v: lint): void = "mac#anth_k_heap_set_segments"
extern fun k_heap_remote_take(h: hid): ptr = "mac#anth_k_heap_remote_take"
extern fun k_heap_remote_load(h: hid): ptr = "mac#anth_k_heap_remote_load"
extern fun k_heap_remote_cas(h: hid, seen: ptr, p: ptr): bool = "mac#anth_k_heap_remote_cas"
(* A heap's owner tag (statistics slot + 1, 0: none) and the calling thread's tag of its last free:
   cells written only with such a tag (tools/lint/tcb.toml, c_cells_hold_their_writes). *)
extern fun k_heap_owner_slot(h: hid): natLte(STATS_SLOTS) = "mac#anth_k_heap_owner_slot"
extern fun k_heap_set_owner_slot(
    h: hid,
    v: natLte(STATS_SLOTS)
): void = "mac#anth_k_heap_set_owner_slot"
extern fun k_heap_address(h: hid): ptr = "mac#anth_k_heap_address"
extern fun k_heap_bytes(): lint = "mac#anth_k_heap_bytes"
extern fun k_block_next(p: ptr): ptr = "mac#anth_k_block_next"
extern fun k_block_set_next(p: ptr, q: ptr): void = "mac#anth_k_block_set_next"
extern fun k_ptr_off(p: ptr): lint = "mac#anth_k_ptr_off"
extern fun k_off_ptr(o: lint): ptr = "mac#anth_k_off_ptr"
extern fun k_class_size(c: cls): int = "mac#anth_k_class_size"
extern fun k_set_class_size(c: cls, v: int): void = "mac#anth_k_set_class_size"
extern fun k_class_of{i:nat | i < CLASS_INDEX}(i: int i): int = "mac#anth_k_class_of"
extern fun k_set_class_of{i:nat | i < CLASS_INDEX}(
    i: int i,
    v: int
): void = "mac#anth_k_set_class_of"
extern fun k_large_free(b: bucket): int = "mac#anth_k_large_free"
extern fun k_set_large_free(b: bucket, s: int): void = "mac#anth_k_set_large_free"
extern fun k_abandoned(i: hid): int = "mac#anth_k_abandoned"
extern fun k_set_abandoned(i: hid, h: int): void = "mac#anth_k_set_abandoned"
extern fun k_abandoned_count(): int = "mac#anth_k_abandoned_count"
extern fun k_set_abandoned_count(n: int): void = "mac#anth_k_set_abandoned_count"
extern fun k_enabled(): int = "mac#anth_k_arena_enabled"
extern fun k_set_enabled(v: int): void = "mac#anth_k_arena_set_enabled"
extern fun k_reserve(): lint = "mac#anth_k_arena_reserve"
extern fun k_set_reserve(v: lint): void = "mac#anth_k_arena_set_reserve"
extern fun k_next_add(n: lint): lint = "mac#anth_k_arena_next_add"
extern fun k_committed_acquire(): lint = "mac#anth_k_committed_acquire"
extern fun k_committed_relaxed(): lint = "mac#anth_k_committed_relaxed"
extern fun k_committed_release(v: lint): void = "mac#anth_k_committed_release"
extern fun k_state(): int = "mac#anth_k_arena_state"
extern fun k_claim(): bool = "mac#anth_k_arena_claim"
extern fun k_ready(): void = "mac#anth_k_arena_ready"
extern fun k_heap_count_add(): int = "mac#anth_k_heap_count_add"
extern fun k_heap_count(): int = "mac#anth_k_heap_count"
extern fun k_libc_fallback_add(): void = "mac#anth_k_libc_fallback_add"
extern fun k_libc_fallback(): lint = "mac#anth_k_libc_fallback"
extern fun k_lock(i: natLt(3)): void = "mac#anth_k_lock"
extern fun k_unlock(i: natLt(3)): void = "mac#anth_k_unlock"
extern fun k_tls_heap(): int = "mac#anth_k_tls_heap"
extern fun k_tls_set_heap(v: int): void = "mac#anth_k_tls_set_heap"
extern fun k_tls_freed_slot(): natLte(STATS_SLOTS) = "mac#anth_k_tls_freed_slot"
extern fun k_tls_set_freed_slot(v: natLte(STATS_SLOTS)): void = "mac#anth_k_tls_set_freed_slot"
extern fun k_key_create(): void = "mac#anth_k_heap_key_create"
extern fun k_key_set(v: int): void = "mac#anth_k_heap_key_set"
extern fun k_key_value(p: ptr): int = "mac#anth_k_key_value"
extern fun k_phys_bytes(): lint = "mac#anth_k_phys_bytes"
extern fun k_map_reserve(n: lint): ptr = "mac#anth_k_map_reserve"
extern fun k_map_failed(p: ptr): bool = "mac#anth_k_map_failed"
extern fun k_unmap(p: ptr, n: lint): void = "mac#anth_k_unmap"
extern fun k_raw_off_aligned(p: ptr): lint = "mac#anth_k_raw_off_aligned"
extern fun k_set_base(p: ptr, off: lint): void = "mac#anth_k_set_base"
extern fun k_protect(off: lint, n: lint): int = "mac#anth_k_protect"
extern fun k_hugepage(off: lint, n: lint): void = "mac#anth_k_hugepage"
extern fun k_populate(n: lint): void = "mac#anth_k_populate"
extern fun k_populate_start(n: lint): void = "mac#anth_k_populate_start"
extern fun k_populate_bytes(p: ptr): lint = "mac#anth_k_populate_bytes"
extern fun k_libc_malloc(n: lint): ptr = "mac#anth_k_libc_malloc"
extern fun k_libc_realloc(p: ptr, n: lint): ptr = "mac#anth_k_libc_realloc"
extern fun k_libc_free(p: ptr): void = "mac#anth_k_libc_free"
extern fun k_zero(p: ptr, n: lint): void = "mac#anth_k_zero"
extern fun k_small_pages(off: lint, n: lint): void = "mac#anth_k_small_pages"
extern fun k_copy(d: ptr, s: ptr, n: lint): void = "mac#anth_k_copy"
extern fun k_size_lint(n: size_t): lint = "mac#anth_k_size_lint"
extern fun k_lint_size(n: lint): size_t = "mac#anth_k_lint_size"
extern fun k_size_max(): lint = "mac#anth_k_size_max"
extern fun k_die(msg: string): void = "mac#anth_k_arena_die"

fun fault_text(f: ArenaFault): string =
    case+ f of
    | FaultCachedHeader() => "cached span header"
    | FaultCachedLink() => "cached span link"
    | FaultUnclassedPage() => "small block in an unclassed page"
    | FaultSmallOutside() => "small block outside the arena"
    | FaultSmallKind() => "small block in a non-small segment"
    | FaultRemoteListEnds() => "remote free list does not end"
    | FaultFreeLink() => "free list link outside the arena"
    | FaultPushRetryLimit() => "remote_push retry limit"
    | FaultFreeOutside() => "free outside the arena"
    | FaultFreeNoHeader() => "free of a block without a segment header"
    | FaultFreeKind() => "free of a block in a segment of unknown kind"
    | FaultNoOwner() => "small segment without an owner heap"

fun arena_fault_die(f: ArenaFault): void = k_die(fault_text(f))

fun lint_of(i: int): lint = g0int2int_int_lint(i)

fun int_of(x: lint): int = g0int2int_lint_int(x)

fun lmin(a: lint, b: lint): lint = if a < b then a else b

(* The heap an index names; an index outside the heap table names none (~1). A range test, not a
   clamp. *)
fun hid_in{i:int}(i: int i): maybe_hid = if i < 0 then ~1 else if i < HEAPS then i else ~1

(* The heap a C cell holds. *)
fun maybe_hid_of(i: int): maybe_hid = hid_in(airlock_int(i))

(* The heap a link (heap + 1; 0 or less names none) points at. *)
fun link_hid(v: int): maybe_hid = let
    val v = airlock_int(v)
in
    if v > 0 then hid_in(v - 1) else ~1
end

(* The segment an index names; an index outside the segment table names none (~1). A range test,
   not a clamp. *)
fun seg_in{i:int}(i: int i): maybe_seg =
    if i < 0 then
        ~1
    else if i < SEGS_MAX then
        i
    else
        ~1

(* The segment a C cell or a computed index holds. *)
fun maybe_seg_of(i: int): maybe_seg = seg_in(airlock_int(i))

(* A class index held in a page header or a lookup table. An index past the last class is the last
   class and a negative one the first: a real clamp, reached only by a corrupted table (the page
   class and the free lists are validated before they are trusted, validate_small). *)
fun clamp_cls(i: int): cls = let
    val i = airlock_int(i)
in
    if i >= 0 then
        (if i < NCLASS then i else NCLASS - 1)
    else
        0
end

(* The page of a segment offset is always below PAGES (the offset is taken modulo the segment
   size); this keeps the type total and maps anything else to the header page 0. *)
fun clamp_page(i: int): pg = let
    val i = airlock_int(i)
in
    if i < 0 then 0 else if i < PAGES then i else 0
end

fun seg_offset(s: seg): lint = lint_of(s) * SEG_SIZE

(* ---- size classes: 16..128 step 16, then four per doubling up to 32 KB ---- *)
fun fill_linear{c:nat | c <= 8} .<8-c>. (c: int c): void =
    if c < 8 then let
        val () = k_set_class_size(c, (c + 1) * 16)
    in
        fill_linear(c + 1)
    end else
        ()

(* The four classes between p and 2p. *)
fun fill_doubling{c:nat | c + 3 < NCLASS}{p:pos | p <= 16384}(c: int c, p: int p): void = let
    val () = k_set_class_size(c, p + p / 4)
    val () = k_set_class_size(c + 1, p + p / 2)
    val () = k_set_class_size(c + 2, p + 3 * p / 4)
in
    k_set_class_size(c + 3, p * 2)
end

fun fill_doublings(): void = let
    val () = fill_doubling(8, 128)
    val () = fill_doubling(12, 256)
    val () = fill_doubling(16, 512)
    val () = fill_doubling(20, 1024)
    val () = fill_doubling(24, 2048)
    val () = fill_doubling(28, 4096)
    val () = fill_doubling(32, 8192)
in
    fill_doubling(36, 16384)
end

fun smallest_fit{c:nat | c < NCLASS} .<NCLASS-c>. (c: int c, size: int): cls =
    if c >= NCLASS - 1 then
        c
    else if k_class_size(c) < size then
        smallest_fit(c + 1, size)
    else
        c

fun fill_class_of{i:nat | i <= CLASS_INDEX} .<CLASS_INDEX-i>. (i: int i, c: cls): void =
    if i < CLASS_INDEX then let
        val c = smallest_fit(c, i * 16)
        val () = k_set_class_of(i, c)
    in
        fill_class_of(i + 1, c)
    end else
        ()

fun build_classes(): void = let
    val () = fill_linear(0)
    val () = fill_doublings()
in
    fill_class_of(0, 0)
end

fun class_for(size: lint): cls = let
    val i = airlock_int(int_of((size + 15L) / 16L))
in
    if i >= 0 then (
        if i < CLASS_INDEX then
            clamp_cls(k_class_of(i))
        else
            NCLASS - 1
    ) else
        0
end

(* ---- reservation ---- *)
(* The configured cap when it can hold the first commit (above the limit: the limit),
   else min(RAM/4, the limit); whole segments. *)
fun reserve_bytes(cap: lint): lint = let
    val phys = k_phys_bytes()
    val base = lmin(if phys > 0L then phys / 4L else 2147483648L, DEFAULT_RESERVE)
    val chosen =
        if cap >= INITIAL_COMMIT then
            lmin(cap, DEFAULT_RESERVE)
        else
            base
in
    chosen - (chosen mod SEG_SIZE)
end

(* Prefault without blocking startup; MADV_POPULATE_WRITE keeps contents. *)
fun prefault_start(c: ArenaConfig): void =
    if c.prefault then
        k_populate_start(INITIAL_COMMIT)
    else
        ()

fun arena_init(c: ArenaConfig): void = let
    val () = build_classes()
    val () = k_key_create()
in
    if not(c.enabled) then
        ()
    else let
        val reserve = reserve_bytes(c.reserve_cap)
    in
        if reserve < INITIAL_COMMIT then
            ()
        else let
            (* Over-reserve one segment so the base can be 2 MB aligned. *)
            val raw = k_map_reserve(reserve + SEG_SIZE)
        in
            if k_map_failed(raw) then
                ()
            else let
                val () = k_set_base(raw, k_raw_off_aligned(raw))
            in
                if k_protect(0L, INITIAL_COMMIT) <> 0 then
                    k_unmap(raw, reserve + SEG_SIZE)
                else let
                    val () = k_hugepage(0L, INITIAL_COMMIT)
                    val () = k_set_reserve(reserve)
                    val () = k_committed_release(INITIAL_COMMIT)
                    val () = k_set_enabled(1)
                in
                    prefault_start(c)
                end
            end
        end
    end
end

implement arena_populate(bytes) = let
    val () = k_populate(k_populate_bytes(bytes))
in
    the_null_ptr
end

fun await_init(): void = if k_state() = 2 then () else await_init()

implement arena_config_default() =
    @{enabled = true, reserve_cap = ARENA_RESERVE_AUTO, prefault = true}

(* Only the thread that won the claim opens the arena; the others wait for it. *)
fun open_claimed(c: ArenaConfig): void = let
    val () = arena_init(c)
in
    k_ready()
end

implement arena_start_init() =
    if k_claim() then
        open_claimed(arena_config_default())
    else
        await_init()

implement arena_configure(c) =
    if k_claim() then let
        val () = open_claimed(c)
    in
        true
    end else
        false

fun ensure_init(): void = if k_state() = 2 then () else arena_start_init()

fun enabled(): bool = k_enabled() <> 0

(* The reservation size stays 0 unless the arena came up, so this is false while it is off. *)
fun in_arena(p: ptr): bool = let
    val off = k_ptr_off(p)
in
    off >= 0L andalso off < k_reserve()
end

(* The segment holding arena offset `off`, or ~1 outside the reservation. *)
fun seg_of(off: lint): maybe_seg =
    if off < 0L then
        ~1
    else if off >= k_reserve() then
        ~1
    else
        maybe_seg_of(int_of(off / SEG_SIZE))

fun page_of(off: lint): pg = clamp_page(int_of((off mod SEG_SIZE) / PAGE_SIZE))

(* ---- commit ---- *)
fun commit_steps{k:nat} .<k>. (done: lint, target: lint, left: int k): @(lint, bool) =
    if done >= target then
        @(done, true)
    else if left = 0 then
        @(done, false)
    else let
        val step = lmin(COMMIT_STEP, k_reserve() - done)
    in
        if step <= 0L then
            @(done, false)
        else if k_protect(done, step) <> 0 then
            @(done, false)
        else let
            val () = k_hugepage(done, step)
        in
            commit_steps(done + step, target, left - 1)
        end
    end

fun commit_to(target: lint): bool =
    if k_committed_acquire() >= target then
        true
    else let
        val () = k_lock(LOCK_COMMIT)
        val @(done, ok) = commit_steps(k_committed_relaxed(), target, 2048)
        val () = k_committed_release(done)
        val () = k_unlock(LOCK_COMMIT)
    in
        ok
    end

(* ---- span cache (large blocks and fresh segments), under LOCK_LARGE ---- *)
(* The segment a span-cache link (segment + 1) names; 0 and less name none. *)
fun link_seg{v:int}(v: int v): maybe_seg = if v > 0 then seg_in(v - 1) else ~1

(* Span-cache links are segment + 1, so the zeroed root table reads as empty. *)
fun list_seg(v: int): maybe_seg = let
    val v = airlock_int(v)
in
    if v = 0 then
        ~1
    else let
        val s = link_seg(v)
    in
        if s >= 0 andalso k_seg_magic(s) = SEG_MAGIC then
            s
        else let
            val () = arena_fault_die(
                if s >= 0 then
                    FaultCachedHeader
                else
                    FaultCachedLink
            )
        in
            ~1
        end
    end
end

(* (best, its predecessor) among spans of at least `want` bytes. *)
fun span_of(s: maybe_seg): lint = if s >= 0 then k_seg_span(s) else 0L

fun best_span{k:nat} .<k>. (
    cur: maybe_seg,
    prev: maybe_seg,
    want: lint,
    best: maybe_seg,
    best_prev: maybe_seg,
    left: int k
): @(maybe_seg, maybe_seg) =
    if left = 0 then
        @(best, best_prev)
    else if cur < 0 then
        @(best, best_prev)
    else let
        val span = k_seg_span(cur)
        val better = span >= want andalso (best < 0 orelse span < span_of(best))
    in
        best_span(
            list_seg(k_seg_next(cur)),
            cur,
            want,
            if better then cur else best,
            if better then prev else best_prev,
            left - 1
        )
    end

fun pop_span(b: bucket, want: lint): maybe_seg = let
    val @(found, prev) = best_span(list_seg(k_large_free(b)), ~1, want, ~1, ~1, SEGS_MAX)
in
    if found < 0 then
        ~1
    else let
        val rest = k_seg_next(found)
        val () =
            if prev >= 0 then
                k_seg_set_next(prev, rest)
            else
                k_set_large_free(b, rest)
    in
        found
    end
end

fun pop_bigger{b:nat | b <= BUCKETS + 1} .<BUCKETS+1-b>. (b: int b, want: lint): maybe_seg =
    if b <= BUCKETS then let
        val s = pop_span(b, want)
    in
        if s >= 0 then s else pop_bigger(b + 1, want)
    end else
        ~1

fun as_bucket(i: int): bucket = let
    val i = airlock_int(i)
in
    if i < 0 then 0 else if i <= BUCKETS then i else 0
end

fun exact_bucket(segments: lint): bucket =
    if segments <= lint_of(BUCKETS) then
        as_bucket(int_of(segments))
    else
        0

(* The bucket of the next bigger span size; the unsorted bucket 0 at the top of the buckets (pop_larger
   asks only for sizes below it). *)
fun bigger_bucket(segments: lint): bucket = let
    val b = exact_bucket(segments)
in
    if b < BUCKETS then b + 1 else 0
end

fun pop_exact(segments: lint, want: lint): maybe_seg =
    if segments <= lint_of(BUCKETS) then
        pop_span(exact_bucket(segments), want)
    else
        ~1

fun pop_larger(segments: lint, want: lint): maybe_seg =
    if segments < lint_of(BUCKETS) then
        pop_bigger(bigger_bucket(segments), want)
    else
        ~1

(* The cached span for a request: the exact size, and for SpanAtLeast the smallest bigger one,
   then the unsorted bucket. *)
fun pop_cached(segments: lint, fit: SpanFit, want: lint): maybe_seg = let
    val first = pop_exact(segments, want)
in
    if first >= 0 then
        first
    else
        case+ fit of
        | SpanExact() => first
        | SpanAtLeast() => let
                val more = pop_larger(segments, want)
            in
                if more >= 0 then more else pop_span(0, want)
            end
end

(* Reuse a cached span first: exact size, else (for large blocks) the
   smallest bigger one, keeping its full span so it returns to its own bucket
   later; otherwise bump the reservation. (segment, span bytes), segment ~1 on failure. *)
fun span_take(segments: lint, fit: SpanFit): @(maybe_seg, lint) = let
    val want = segments * SEG_SIZE
    val () = k_lock(LOCK_LARGE)
    val s = pop_cached(segments, fit, want)
    val () = k_unlock(LOCK_LARGE)
in
    if s >= 0 then
        @(s, k_seg_span(s))
    else let
        val offset = k_next_add(want)
    in
        if offset + want > k_reserve() then
            @(~1, 0L)
        else if not(commit_to(offset + want)) then
            @(~1, 0L)
        else
            @(seg_of(offset), want)
    end
end

fun large_release(s: seg): void = let
    val b = exact_bucket(k_seg_span(s) / SEG_SIZE)
    val () = k_lock(LOCK_LARGE)
    val () = k_seg_set_next(s, k_large_free(b))
    val () = k_set_large_free(b, s + 1)
in
    k_unlock(LOCK_LARGE)
end

(* ---- heaps ---- *)
fun adopt_abandoned(): maybe_hid = let
    val () = k_lock(LOCK_ABANDONED)
    val i = link_hid(k_abandoned_count())
    val h =
        if i >= 0 then let
            val () = k_set_abandoned_count(i)
        in
            maybe_hid_of(k_abandoned(i))
        end else
            ~1
    val () = k_unlock(LOCK_ABANDONED)
in
    h
end

(* A finished thread leaves its heap (free lists, segments, pending remote
   frees) to the next thread that starts. *)
implement arena_heap_abandon(value) = let
    val h = link_hid(k_key_value(value))
in
    if h < 0 then
        ()
    else let
        val () = k_lock(LOCK_ABANDONED)
        val n = maybe_hid_of(k_abandoned_count())
        val () =
            if n >= 0 then let
                val () = k_set_abandoned(n, h)
            in
                k_set_abandoned_count(n + 1)
            end else
                ()
    in
        k_unlock(LOCK_ABANDONED)
    end
end

fun fresh_heap(): maybe_hid = let
    val fresh = maybe_hid_of(k_heap_count_add())
in
    if fresh >= 0 then let
        val () = k_heap_set_index(fresh, fresh)
        val () = k_heap_set_next_page(fresh, PAGES)
        val () = k_heap_set_segment(fresh, ~1)
    in
        fresh
    end else
        ~1
end

fun heap_source(adopted: maybe_hid): maybe_hid = if adopted >= 0 then adopted else fresh_heap()

fun heap_create(): maybe_hid = let
    val h = heap_source(adopt_abandoned())
    val () = if h >= 0 then k_key_set(h + 1) else ()
in
    h
end

fun current_heap(): maybe_hid = link_hid(k_tls_heap())

fun first_heap(): maybe_hid = let
    val created = heap_create()
    val () = k_tls_set_heap(created + 1)
in
    created
end

implement arena_first_heap() = first_heap()

fun heap(): maybe_hid = let
    val h = current_heap()
in
    if h >= 0 then h else first_heap()
end

(* A small block's class, after checking that `p` lies in a small segment
   page with a class: anything else is a corrupted free list. *)
fun page_class(s: seg, off: lint): cls = let
    val c = k_seg_class(s, page_of(off))
in
    if c >= NCLASS then let
        val () = arena_fault_die(FaultUnclassedPage)
    in
        0
    end else
        clamp_cls(c)
end

fun validate_small(p: ptr): cls = let
    val off = k_ptr_off(p)
    val s = seg_of(off)
in
    if s < 0 then let
        val () = arena_fault_die(FaultSmallOutside)
    in
        0
    end else if k_seg_kind(s) <> SEG_SMALL then let
        val () = arena_fault_die(FaultSmallKind)
    in
        0
    end else
        page_class(s, off)
end

fun push_free(h: hid, c: cls, p: ptr): void = let
    val () = k_block_set_next(p, k_heap_free(h, c))
in
    k_heap_set_free(h, c, p)
end

(* A remote free list longer than this is not one the arena can hold: it loops (a block
   freed twice). Reaching it is a visible arena_fault_die, never a list cut short in silence. *)
macdef DRAIN_BLOCK_LIMIT = 1073741824

fun drain_list_with_limit{f:nat} .<f>. (left: int f, h: hid, p: ptr): void =
    if ptr_is_null(p) then
        ()
    else if left = 0 then
        arena_fault_die(FaultRemoteListEnds)
    else let
        val next = k_block_next(p)
        val c = validate_small(p)
        val () = push_free(h, c, p)
    in
        drain_list_with_limit(left - 1, h, next)
    end

fun drain_list(h: hid, p: ptr): void = drain_list_with_limit(DRAIN_BLOCK_LIMIT, h, p)

fun drain_remote(h: hid): void = drain_list(h, k_heap_remote_take(h))

fun pop_free(h: hid, c: cls): ptr = let
    val p = k_heap_free(h, c)
in
    if ptr_is_null(p) then
        p
    else let
        val next = k_block_next(p)
        val () =
            if ptr_is_null(next) then
                ()
            else if seg_of(k_ptr_off(next)) < 0 then
                arena_fault_die(FaultFreeLink)
            else
                ()
        val () = k_heap_set_free(h, c, next)
    in
        p
    end
end

fun mark_pages{i:nat | i <= PAGES} .<PAGES-i>. (s: seg, i: int i): void =
    if i < PAGES then let
        val () = k_seg_set_class(s, i, CLASS_NONE)
    in
        mark_pages(s, i + 1)
    end else
        ()

fun fresh_segment(h: hid): bool = let
    val @(s, _) = span_take(1L, SpanExact)
in
    if s < 0 then
        false
    else let
        val () = k_seg_reset(s)
        val () = k_seg_set_magic(s, SEG_MAGIC)
        val () = k_seg_set_kind(s, SEG_SMALL)
        val () = k_seg_set_owner(s, h)
        val () = k_seg_set_span(s, SEG_SIZE)
        val () = k_seg_set_next(s, 0)
        val () = mark_pages(s, 0)
        val () = k_heap_set_segment(h, s)
        val () = k_heap_set_next_page(h, 1) (* page 0 holds the header *)
        val () = k_heap_set_segments(h, k_heap_segments(h) + 1L)
    in
        true
    end
end

fun new_page(h: hid, c: cls): bool =
    if k_heap_next_page(h) >= PAGES andalso not(fresh_segment(h)) then
        false
    else let
        val s = maybe_seg_of(k_heap_segment(h))
        val page = clamp_page(k_heap_next_page(h))
    in
        if s < 0 then
            false
        else if page < 1 then
            false
        else if page >= PAGES then
            false
        else let
            val () = k_heap_set_next_page(h, page + 1)
            val () = k_seg_set_class(s, page, c)
            val start = seg_offset(s) + lint_of(page) * PAGE_SIZE
            val size = lint_of(k_class_size(c))
            val () = k_heap_set_bump(h, c, start)
        in
            let
                val () = k_heap_set_bump_end(h, c, start + (PAGE_SIZE / size) * size)
            in
                true
            end
        end
    end

fun bump_take(h: hid, c: cls): ptr = let
    val b = k_heap_bump(h, c)
in
    if b < k_heap_bump_end(h, c) then let
        val () = k_heap_set_bump(h, c, b + lint_of(k_class_size(c)))
    in
        k_off_ptr(b)
    end else
        the_null_ptr
end

fun small_alloc(h: hid, c: cls): ptr = let
    val p = pop_free(h, c)
in
    if ptr_isnot_null(p) then
        p
    else let
        val p = bump_take(h, c)
    in
        if ptr_isnot_null(p) then
            p
        else let
            val () = drain_remote(h)
            val p = pop_free(h, c)
        in
            if ptr_isnot_null(p) then
                p
            else if new_page(h, c) then
                bump_take(h, c)
            else
                the_null_ptr
        end
    end
end

fun large_alloc(h: maybe_hid, size: lint): ptr = let
    val segments = (PAGE_SIZE + size + SEG_SIZE - 1L) / SEG_SIZE
    val @(s, span) = span_take(segments, SpanAtLeast)
in
    if s < 0 then
        the_null_ptr
    else let
        (* A block that fills a small part of its span keeps 4 KiB pages (set before the header is first touched):
       a 2 MiB huge page would make the whole span resident. *)
        val () =
            if size + PAGE_SIZE < span / 2L then
                k_small_pages(seg_offset(s), span)
            else
                ()
        val () = k_seg_set_magic(s, SEG_MAGIC)
        val () = k_seg_set_kind(s, SEG_LARGE)
        val () = k_seg_set_owner(s, h)
        val () = k_seg_set_span(s, span)
        val () = k_seg_set_usable(s, span - PAGE_SIZE)
        val () = k_seg_set_next(s, 0)
        val () =
            if h >= 0 then
                k_heap_set_segments(h, k_heap_segments(h) + 1L)
            else
                ()
    in
        k_off_ptr(seg_offset(s) + PAGE_SIZE)
    end
end

fun libc_fallback(size: lint): ptr = let
    val () = k_libc_fallback_add()
in
    k_libc_malloc(if size > 0L then size else 1L)
end

fun alloc_in(h: maybe_hid, size: lint): ptr =
    if size > SMALL_MAX then
        large_alloc(h, size)
    else if h >= 0 then
        small_alloc(h, class_for(size))
    else
        large_alloc(h, size)

fun alloc(size: lint): ptr = let
    val () = ensure_init()
in
    if not(enabled()) then
        libc_fallback(size)
    else let
        val h = heap()
        val p = alloc_in(h, size)
    in
        if ptr_isnot_null(p) then
            p
        else
            libc_fallback(size)
    end
end

fun usable(p: ptr): lint =
    if ptr_is_null(p) then
        0L
    else if not(in_arena(p)) then
        0L
    else let
        val off = k_ptr_off(p)
        val s = seg_of(off)
    in
        if s < 0 then
            0L
        else if k_seg_kind(s) = SEG_LARGE then
            k_seg_usable(s)
        else let
            val c = validate_small(p)
        in
            lint_of(k_class_size(c))
        end
    end

(* Lock-free push: a CAS fails only when another thread's push succeeded.
   CAS_RETRY_LIMIT is a contention cap, not termination fuel and not a proof:
   the retry count depends on other threads. Reaching it is a visible arena_fault_die
   (a broken protocol), never a silent result. *)
macdef CAS_RETRY_LIMIT = 268435456

fun remote_push_with_limit{f:nat} .<f>. (left: int f, owner: hid, p: ptr): void =
    if left = 0 then
        arena_fault_die(FaultPushRetryLimit)
    else let
        val seen = k_heap_remote_load(owner)
        val () = k_block_set_next(p, seen)
    in
        if k_heap_remote_cas(owner, seen, p) then
            ()
        else
            remote_push_with_limit(left - 1, owner, p)
    end

fun remote_push(owner: hid, p: ptr): void = remote_push_with_limit(CAS_RETRY_LIMIT, owner, p)

(* Statistics tag of a freed block for arena_freed_slot: the owner thread's
   slot + 1 when another thread owns the heap, else 0. *)
fun foreign_slot(owner: maybe_hid, self: maybe_hid): natLte(STATS_SLOTS) =
    if owner < 0 then
        0
    else if owner = self then
        0
    else
        k_heap_owner_slot(owner)

(* A block of a large segment goes back to the span cache. *)
fun release_large(s: seg, owner: maybe_hid): void = let
    val () = k_tls_set_freed_slot(foreign_slot(owner, current_heap()))
in
    large_release(s)
end

(* A block of a small segment goes back to its owner heap: onto its free list when the owner is the
   calling thread, else onto the owner's remote stack. *)
fun release_small(s: seg, off: lint, p: ptr, owner: maybe_hid): void = let
    val c = page_class(s, off)
    val self = current_heap()
    val () = k_tls_set_freed_slot(foreign_slot(owner, self))
in
    if owner < 0 then
        arena_fault_die(FaultNoOwner)
    else if owner = self then
        push_free(owner, c, p)
    else let
        val () = remote_push(owner, p)
    in
        if self >= 0 then
            k_heap_set_remote_frees(self, k_heap_remote_frees(self) + 1L)
        else
            ()
    end
end

fun release(p: ptr): void =
    if ptr_is_null(p) then
        k_tls_set_freed_slot(0)
    else if not(in_arena(p)) then let
        val () = k_tls_set_freed_slot(0)
    in
        k_libc_free(p)
    end else let
        val off = k_ptr_off(p)
        val s = seg_of(off)
    in
        if s < 0 then
            arena_fault_die(FaultFreeOutside)
        else if k_seg_magic(s) <> SEG_MAGIC then
            arena_fault_die(FaultFreeNoHeader)
        else let
            val owner = maybe_hid_of(k_seg_owner(s))
        in
            if k_seg_kind(s) = SEG_LARGE then
                release_large(s, owner)
            else if k_seg_kind(s) <> SEG_SMALL then
                arena_fault_die(FaultFreeKind)
            else
                release_small(s, off, p, owner)
        end
    end

fun resize(p: ptr, size: lint): ptr =
    if ptr_is_null(p) then
        alloc(size)
    else if not(in_arena(p)) then
        k_libc_realloc(p, size)
    else let
        val have = usable(p)
    in
        if size <= have andalso size > have / 2L then
            p
        else let
            val next = alloc(size)
        in
            if ptr_is_null(next) then
                next
            else let
                val () = k_copy(next, p, lmin(have, size))
                val () = release(p)
            in
                next
            end
        end
    end

(* ---- exported API ---- *)
implement arena_malloc(size) = alloc(k_size_lint(size))

implement arena_calloc(count, size) = let
    val n = k_size_lint(count)
    val each = k_size_lint(size)
in
    if each > 0L andalso n > k_size_max() / each then
        the_null_ptr
    else let
        val p = alloc(n * each)
    in
        if ptr_isnot_null(p) then let
            val () = k_zero(p, n * each)
        in
            p
        end else
            p
    end
end

implement arena_realloc(p, size) = resize(p, k_size_lint(size))

implement arena_free(p) = release(p)

implement arena_usable(p) = k_lint_size(usable(p))

(* Every ATS allocation is counted (heap_allocs) when the counters are on; off, the note returns at
   its first test. *)
extern fun arena_counting(): int = "mac#anth_k_perf_enabled"

(* Off (the app), the cost is one inlined load and branch; the call is made only while counting. *)
fun count_alloc(): void =
    if arena_counting() <> 0 then
        performance_note(PERF_HEAP_ALLOCS, 1)
    else
        ()

implement arena_hook_malloc(size) = let
    val () = count_alloc()
in
    arena_malloc(size)
end

implement arena_hook_calloc(count, size) = let
    val () = count_alloc()
in
    arena_calloc(count, size)
end

implement arena_hook_realloc(p, size) = arena_realloc(p, size)

implement arena_hook_free(p) = arena_free(p)

implement arena_set_owner_slot(slot) = let
    val () = ensure_init()
    val h = heap()
in
    if h >= 0 then
        k_heap_set_owner_slot(h, slot)
    else
        ()
end

implement arena_freed_slot() = k_tls_freed_slot()

fun heap_tally(tally: HeapTally, i: hid): lint =
    case+ tally of
    | TallySegments() => k_heap_segments(i)
    | TallyRemoteFrees() => k_heap_remote_frees(i)

fun heap_sum{i:nat | i <= HEAPS} .<HEAPS-i>. (tally: HeapTally, i: int i, n: int, acc: lint): lint =
    if i >= HEAPS then
        acc
    else if i < n then
        heap_sum(tally, i + 1, n, acc + heap_tally(tally, i))
    else
        acc

fun heaps_used(): int = let
    val n = k_heap_count()
in
    if n > HEAPS then HEAPS else n
end

implement arena_stat(field) = let
    val () = ensure_init()
in
    if field = 0 then
        k_reserve()
    else if field = 1 then
        k_committed_acquire()
    else if field = 2 then
        heap_sum(TallySegments, 0, heaps_used(), 0L)
    else if field = 3 then
        lint_of(heaps_used())
    else if field = 4 then
        heap_sum(TallyRemoteFrees, 0, heaps_used(), 0L)
    else if field = 5 then
        k_libc_fallback()
    else
        lint_of(k_enabled())
end

implement arena_heap_address(heap) = let
    val h = maybe_hid_of(heap)
in
    if h >= 0 then k_heap_address(h) else the_null_ptr
end

implement arena_heap_size() = k_heap_bytes()
