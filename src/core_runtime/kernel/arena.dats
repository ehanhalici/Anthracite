(* Arena allocator (see arena.sats), pure ATS2 over the cells of kernel.cats and the memory the system gives
   (os/memory.sats). Invariants:
   - A segment is 2 MB aligned; its header (first 64 KB page) names its kind,
     owner heap and page classes.
   - Only the owning thread touches a heap's free lists and bump offsets;
     other threads touch exactly its lock line: they put a freed block on its
     `remote` list under the heap's own lock, and the owner takes the whole
     list under it when it runs out of blocks. Allocating a small block and
     freeing an own one take no lock.
   - Global state (reservation bump, commit level, span cache) is touched only
     for a new 2 MB segment or a block above 32 KB, and by a thread that has no
     heap yet.
   - Lock order: a thread holds at most one of these locks at a time (a heap's,
     LOCK_COMMIT, LOCK_LARGE, LOCK_ABANDONED). Under a lock nothing is
     allocated, logged or stopped; the only system calls are the ones the lock
     is there for: opening the arena and raising the commit level (LOCK_COMMIT).
   - Heap, class, segment, page and bucket indexes reaching a macro are static
     naturals below their table sizes; addresses read back from memory are
     validated (validate_small / seg_of) before they are trusted.
   No function here allocates: all values are flat. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % on int (arith_strict) and on llint (arith64_strict: offsets, sizes, spans,
   counters, the reservation size and the commit level) proves that its result fits. *)
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"
staload "airlock.sats"
staload "core_runtime/kernel/arena.sats"
staload "core_runtime/kernel/thread_stats.sats"
staload "core_runtime/performance.sats"
staload "os/memory.sats"
staload "os/threads.sats"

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
#define SEG_SIZE 2097152LL
#define PAGE_SIZE 65536LL
#define SMALL_MAX 32768LL
#define CLASS_NONE 255
#define SEG_SMALL 1
#define SEG_LARGE 2
#define SEG_MAGIC 1095652424
(* The class byte of page 0, the header's: CLASS_NONE in a small segment, as no block lies there. A
   large segment has no page with a class and keeps in it whether its span was told to take 4 KiB pages
   (tell_small_pages). A span stays as it was told: it is never told back, split or joined. *)
#define SPAN_PAGES_ANY 0
#define SPAN_PAGES_SMALL 1
macdef INITIAL_COMMIT = ARENA_RESERVE_MIN

(* The same as an index: no reservation is smaller. *)
stadef ARENA_FIRST = 104857600

#define COMMIT_STEP 67108864LL
macdef DEFAULT_RESERVE = ARENA_RESERVE_LIMIT

(* What each lock protects: the commit level and whether the arena is open; the span cache; the
   abandoned heaps. *)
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

(* The bytes the segment table spans: SEGS_MAX segments of SEG_SIZE, 64 GiB, the largest
   reservation (ARENA_RESERVE_LIMIT). An arena offset lies below it. *)
stadef SEG_BYTES = 2097152
stadef PAGE_BYTES = 65536
stadef SMALL_BYTES = 32768
stadef ARENA_SPAN = 68719476736
typedef Off = [v:nat | v < ARENA_SPAN] llint(v)
(* The reservation size and the commit level: at most the table span (reserve_bytes; the commit
   never passes the reservation, commit_steps). *)
typedef Reserve = [v:nat | v <= ARENA_SPAN] llint(v)
(* The bytes of a span: whole segments, at most the segments of the largest request a reservation
   can hold (large_alloc). *)
stadef SPAN_MAX = ARENA_SPAN + SEG_BYTES
typedef Span = [v:nat | v <= SPAN_MAX] llint(v)
(* A heap's bump cells: the end is a page end of a segment, the offset at most one block past it
   (bump_take stops below the end). *)
typedef BumpEnd = [v:nat | v <= ARENA_SPAN] llint(v)
typedef Bump = [v:nat | v <= ARENA_SPAN + SMALL_BYTES] llint(v)
(* A block size the arena serves itself: at most the table span (alloc sends anything above it,
   and a size below 0, to libc). *)
typedef ArenaSize = [v:nat | v <= ARENA_SPAN] llint(v)

(* How a span request is met: a cached span of exactly the size, or else the smallest bigger one. *)
datatype SpanFit =
      SpanExact
    | SpanAtLeast

(* Where a span comes from: the cache, whose segments carry the header large_alloc wrote, or the
   reservation, whose memory nothing has touched. *)
datatype SpanSource =
      SpanCached
    | SpanFresh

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
    | FaultFreeNoHeader
    | FaultFreeKind
    | FaultNoOwner

(* The permission to touch what a lock protects: ArenaHeld(l) for the lock LOCK_* = l of the arena,
   HeapHeld(h) for the lock of heap h. Linear proofs, erased at compile time. Only taking the lock
   gives one (the constructors are not visible past this block) and only the release takes it back,
   so an access without the lock and a lock left held do not compile. *)
local
    dataview ArenaLocked(l:int) =
        | {l:int} ArenaLockedIntro(l) of ()

    dataview HeapLocked(h:int) =
        | {h:int} HeapLockedIntro(h) of ()
in
    viewdef ArenaHeld(l:int) = ArenaLocked(l)
    viewdef HeapHeld(h:int) = HeapLocked(h)
end

extern fun k_commit_lock():<!wrt>(ArenaHeld(LOCK_COMMIT) | void) = "mac#anth_k_commit_lock"
extern fun k_commit_unlock(pf: ArenaHeld(LOCK_COMMIT) | (*none*) ):<!wrt> void = "mac#anth_k_commit_unlock"
extern fun k_large_lock():<!wrt>(ArenaHeld(LOCK_LARGE) | void) = "mac#anth_k_large_lock"
extern fun k_large_unlock(pf: ArenaHeld(LOCK_LARGE) | (*none*) ):<!wrt> void = "mac#anth_k_large_unlock"
extern fun k_abandoned_lock():<!wrt>(ArenaHeld(LOCK_ABANDONED) | void) = "mac#anth_k_abandoned_lock"
extern fun k_abandoned_unlock(pf: ArenaHeld(LOCK_ABANDONED) | (*none*) ):<!wrt> void = "mac#anth_k_abandoned_unlock"
extern fun k_heap_lock{h:nat | h < HEAPS}(
    h: int h
):<!wrt>(HeapHeld(h) | void) = "mac#anth_k_heap_lock"
extern fun k_heap_unlock{h:nat | h < HEAPS}(
    pf: HeapHeld(h) | h: int h
):<!wrt> void = "mac#anth_k_heap_unlock"
extern fun k_seg_reset(s: seg):<!wrt> void = "mac#anth_k_seg_reset"
extern fun k_seg_magic(s: seg):<!ref> int = "mac#anth_k_seg_magic"
extern fun k_seg_set_magic(s: seg, v: int):<!wrt> void = "mac#anth_k_seg_set_magic"
extern fun k_seg_kind(s: seg):<!ref> int = "mac#anth_k_seg_kind"
extern fun k_seg_set_kind(s: seg, v: int):<!wrt> void = "mac#anth_k_seg_set_kind"
extern fun k_seg_owner(s: seg):<!ref> I32 = "mac#anth_k_seg_owner"
extern fun k_seg_set_owner(s: seg, v: int):<!wrt> void = "mac#anth_k_seg_set_owner"
(* The link of a cached span: it has a meaning only in the span cache. *)
extern fun k_seg_next(pf: !ArenaHeld(LOCK_LARGE) | s: seg):<!ref> int = "mac#anth_k_seg_next"
extern fun k_seg_set_next(
    pf: !ArenaHeld(LOCK_LARGE) | s: seg,
    v: int
):<!wrt> void = "mac#anth_k_seg_set_next"
(* Segment headers lie in memory the arena hands out next to user blocks: what they hold is read as
   any 64-bit value and validated where it is read (list_seg, large_release). *)
extern fun k_seg_span(s: seg):<!ref> I64 = "mac#anth_k_seg_span"
extern fun k_seg_set_span(s: seg, v: llint):<!wrt> void = "mac#anth_k_seg_set_span"
extern fun k_seg_usable(s: seg):<!ref> I64 = "mac#anth_k_seg_usable"
extern fun k_seg_set_usable(s: seg, v: llint):<!wrt> void = "mac#anth_k_seg_set_usable"
extern fun k_seg_class(s: seg, p: pg):<!ref> int = "mac#anth_k_seg_class"
extern fun k_seg_set_class(s: seg, p: pg, c: int):<!wrt> void = "mac#anth_k_seg_set_class"
extern fun k_heap_free(h: hid, c: cls):<!ref> ptr = "mac#anth_k_heap_free"
extern fun k_heap_set_free(h: hid, c: cls, p: ptr):<!wrt> void = "mac#anth_k_heap_set_free"
(* The heap table's cells (static storage of kernel.cats), each written only through the typed
   binding below and read back as that type (tools/lint/tcb.toml, c_cells_hold_their_writes). *)
extern fun k_heap_bump(h: hid, c: cls):<!ref> Bump = "mac#anth_k_heap_bump"
extern fun k_heap_set_bump(h: hid, c: cls, v: Bump):<!wrt> void = "mac#anth_k_heap_set_bump"
extern fun k_heap_bump_end(h: hid, c: cls):<!ref> BumpEnd = "mac#anth_k_heap_bump_end"
extern fun k_heap_set_bump_end(
    h: hid,
    c: cls,
    v: BumpEnd
):<!wrt> void = "mac#anth_k_heap_set_bump_end"
extern fun k_heap_segment(h: hid):<!ref> maybe_seg = "mac#anth_k_heap_segment"
extern fun k_heap_set_segment(h: hid, v: maybe_seg):<!wrt> void = "mac#anth_k_heap_set_segment"
extern fun k_heap_next_page(h: hid):<!ref> natLte(PAGES) = "mac#anth_k_heap_next_page"
extern fun k_heap_set_next_page(
    h: hid,
    v: natLte(PAGES)
):<!wrt> void = "mac#anth_k_heap_set_next_page"
extern fun k_heap_set_index(h: hid, v: int):<!wrt> void = "mac#anth_k_heap_set_index"
extern fun k_heap_remote_frees(h: hid):<!ref> Count64 = "mac#anth_k_heap_remote_frees"
extern fun k_heap_set_remote_frees(
    h: hid,
    v: Count64
):<!wrt> void = "mac#anth_k_heap_set_remote_frees"
extern fun k_heap_segments(h: hid):<!ref> Count64 = "mac#anth_k_heap_segments"
extern fun k_heap_set_segments(h: hid, v: Count64):<!wrt> void = "mac#anth_k_heap_set_segments"
(* The blocks of heap h other threads freed, linked through their first word. *)
extern fun k_heap_remote{h:nat | h < HEAPS}(
    pf: !HeapHeld(h) | h: int h
):<!ref> ptr = "mac#anth_k_heap_remote"
extern fun k_heap_set_remote{h:nat | h < HEAPS}(
    pf: !HeapHeld(h) | h: int h,
    p: ptr
):<!wrt> void = "mac#anth_k_heap_set_remote"
(* A heap's owner tag (statistics slot + 1, 0: none) and the calling thread's tag of its last free:
   cells written only with such a tag (tools/lint/tcb.toml, c_cells_hold_their_writes). *)
extern fun k_heap_owner_slot(h: hid):<!ref> natLte(STATS_SLOTS) = "mac#anth_k_heap_owner_slot"
extern fun k_heap_set_owner_slot(
    h: hid,
    v: natLte(STATS_SLOTS)
):<!wrt> void = "mac#anth_k_heap_set_owner_slot"
extern fun k_heap_address(h: hid):<> ptr = "mac#anth_k_heap_address"
extern fun k_heap_bytes():<> llint = "mac#anth_k_heap_bytes"
extern fun k_block_next(p: ptr):<!ref> ptr = "mac#anth_k_block_next"
extern fun k_block_set_next(p: ptr, q: ptr):<!wrt> void = "mac#anth_k_block_set_next"
(* The distance of an address from the arena base, any 64-bit value (validated by arena_off). *)
extern fun k_ptr_off(p: ptr):<!ref> I64 = "mac#anth_k_ptr_off"
extern fun k_off_ptr(o: llint):<!ref> ptr = "mac#anth_k_off_ptr"
(* The class of each 16-byte size step, written once by build_classes (c_cells_hold_their_writes). *)
extern fun k_class_of{i:nat | i < CLASS_INDEX}(i: int i):<!ref> cls = "mac#anth_k_class_of"
extern fun k_set_class_of{i:nat | i < CLASS_INDEX}(
    i: int i,
    v: cls
):<!wrt> void = "mac#anth_k_set_class_of"
extern fun k_large_free(pf: !ArenaHeld(LOCK_LARGE) | b: bucket):<!ref> int = "mac#anth_k_large_free"
extern fun k_set_large_free(
    pf: !ArenaHeld(LOCK_LARGE) | b: bucket,
    s: int
):<!wrt> void = "mac#anth_k_set_large_free"
(* The abandoned-heap stack (c_cells_hold_their_writes). *)
extern fun k_abandoned(pf: !ArenaHeld(LOCK_ABANDONED) | i: hid):<!ref> hid = "mac#anth_k_abandoned"
extern fun k_set_abandoned(
    pf: !ArenaHeld(LOCK_ABANDONED) | i: hid,
    h: hid
):<!wrt> void = "mac#anth_k_set_abandoned"
extern fun k_abandoned_count(pf: !ArenaHeld(LOCK_ABANDONED) | (*none*) ):<!ref> natLte(HEAPS) = "mac#anth_k_abandoned_count"
extern fun k_set_abandoned_count(
    pf: !ArenaHeld(LOCK_ABANDONED) | n: natLte(HEAPS)
):<!wrt> void = "mac#anth_k_set_abandoned_count"
extern fun k_enabled():<!ref> int = "mac#anth_k_arena_enabled"
extern fun k_set_enabled(v: int):<!wrt> void = "mac#anth_k_arena_set_enabled"
(* The reservation size and the commit level: root cells written only as a Reserve and read back as
   one (tools/lint/tcb.toml, c_cells_hold_their_writes). *)
extern fun k_reserve():<!ref> Reserve = "mac#anth_k_arena_reserve"
extern fun k_set_reserve(v: Reserve):<!wrt> void = "mac#anth_k_arena_set_reserve"
(* The reservation bump before adding n: any 64-bit value (validated by arena_off). *)
extern fun k_next_add(n: llint):<!wrt> I64 = "mac#anth_k_arena_next_add"
extern fun k_committed(pf: !ArenaHeld(LOCK_COMMIT) | (*none*) ):<!ref> Reserve = "mac#anth_k_committed"
extern fun k_set_committed(
    pf: !ArenaHeld(LOCK_COMMIT) | v: Reserve
):<!wrt> void = "mac#anth_k_set_committed"
(* Whether the arena is open: 0 until open_once has run arena_init. *)
extern fun k_opened(pf: !ArenaHeld(LOCK_COMMIT) | (*none*) ):<!ref> int = "mac#anth_k_arena_opened"
extern fun k_set_opened(
    pf: !ArenaHeld(LOCK_COMMIT) | v: int
):<!wrt> void = "mac#anth_k_arena_set_opened"
(* The heap count is an atomic fetch_add cell: nothing bounds it but its C int width. *)
extern fun k_heap_count_add():<!wrt> I32 = "mac#anth_k_heap_count_add"
extern fun k_heap_count():<!ref> I32 = "mac#anth_k_heap_count"
extern fun k_libc_fallback_add():<!wrt> void = "mac#anth_k_libc_fallback_add"
extern fun k_libc_fallback():<!ref> llint = "mac#anth_k_libc_fallback"
(* The calling thread's heap + 1, 0: none yet (c_cells_hold_their_writes). *)
extern fun k_tls_heap():<!ref> natLte(HEAPS) = "mac#anth_k_tls_heap"
extern fun k_tls_set_heap(v: natLte(HEAPS)):<!wrt> void = "mac#anth_k_tls_set_heap"
extern fun k_tls_freed_slot():<!ref> natLte(STATS_SLOTS) = "mac#anth_k_tls_freed_slot"
extern fun k_tls_set_freed_slot(
    v: natLte(STATS_SLOTS)
):<!wrt> void = "mac#anth_k_tls_set_freed_slot"
extern fun k_key_create():<!wrt> void = "mac#anth_k_heap_key_create"
extern fun k_key_set(word: ptr):<!wrt> void = "mac#anth_k_heap_key_set"
(* A number in the place of a pointer, as POSIX hands a thread and a key destructor their word: any 64-bit
   value comes back as it went in. *)
extern fun k_word_ptr(v: llint):<> ptr = "mac#anth_k_word_ptr"
extern fun k_ptr_word(p: ptr):<> I64 = "mac#anth_k_ptr_word"
(* Where the reservation starts: null until arena_open has one. *)
extern fun k_set_base(p: ptr):<!wrt> void = "mac#anth_k_set_base"
(* The C library's own allocator, for what the arena does not serve; C makes a size_t of a size. *)
extern fun libc_malloc(n: llint):<!wrt> ptr = "mac#malloc"
extern fun libc_realloc(p: ptr, n: llint):<!wrt> ptr = "mac#realloc"
extern fun libc_free(p: ptr):<!wrt> void = "mac#free"
(* Both answer the address they were given. *)
extern fun libc_memset(p: ptr, byte: int, n: llint):<!wrt> ptr = "mac#memset"
extern fun libc_memcpy(d: ptr, s: ptr, n: llint):<!wrt> ptr = "mac#memcpy"
(* A size_t as the long C converts it to: any 64-bit value (a size from 2^63 up reads below 0). *)
extern fun k_size_lint(n: size_t):<> I64 = "mac#anth_k_size_lint"
extern fun k_lint_size(n: llint):<> size_t = "mac#anth_k_lint_size"

(* PTRDIFF_MAX, the largest object C can address: LONG_MAX of the LP64 build
   (c_long_long_is_64_bits). *)
stadef SIZE_LIMIT = 9223372036854775807

macdef SIZE_LIMIT_VALUE = 9223372036854775807LL

macdef stderr = $extval(ptr, "stderr")

extern fun libc_fputs(text: string, file: ptr):<!wrt> int = "mac#fputs"
extern fun libc_abort():<!wrt> void = "mac#abort"

(* The whole line, so that it is written at once. *)
fn fault_text(f: ArenaFault):<> string =
    case+ f of
    | FaultCachedHeader() => "anthracite: arena invariant violated: cached span header\n"
    | FaultCachedLink() => "anthracite: arena invariant violated: cached span link\n"
    | FaultUnclassedPage() =>
        "anthracite: arena invariant violated: small block in an unclassed page\n"
    | FaultSmallOutside() => "anthracite: arena invariant violated: small block outside the arena\n"
    | FaultSmallKind() =>
        "anthracite: arena invariant violated: small block in a non-small segment\n"
    | FaultRemoteListEnds() =>
        "anthracite: arena invariant violated: remote free list does not end\n"
    | FaultFreeLink() => "anthracite: arena invariant violated: free list link outside the arena\n"
    | FaultFreeNoHeader() =>
        "anthracite: arena invariant violated: free of a block without a segment header\n"
    | FaultFreeKind() =>
        "anthracite: arena invariant violated: free of a block in a segment of unknown kind\n"
    | FaultNoOwner() =>
        "anthracite: arena invariant violated: small segment without an owner heap\n"

fn arena_fault_die(f: ArenaFault):<!wrt> void = let
    (* nothing is left to tell an error to: the program stops here *)
    val _ = libc_fputs(fault_text(f), stderr)
in
    libc_abort()
end

fn llmin(a: llint, b: llint):<> llint = if a < b then a else b

(* An indexed int as an llint, the same value. *)
fn llint_of{v:int}(v: int(v)):<> llint(v) = g1int2int_int_llint(v)

(* The heap an index names: the heap count's old value, a segment header's owner, a caller's heap
   index. An index outside the heap table names none (~1). A range test, not a clamp. *)
fn hid_in{i:int}(i: int i):<> maybe_hid = if i < 0 then ~1 else if i < HEAPS then i else ~1

(* The segment an index names; an index outside the segment table names none (~1). A range test,
   not a clamp. *)
fn seg_in{i:int}(i: int i):<> maybe_seg =
    if i < 0 then
        ~1
    else if i < SEGS_MAX then
        i
    else
        ~1

fn seg_offset(s: seg):<> [v:nat | v <= ARENA_SPAN - SEG_BYTES] llint(v) = llint_of(s) * SEG_SIZE

(* An arena offset: off when it lies in the reservation, else ~1. The reservation never passes the
   segment table (Reserve), so an offset below it is below the table: its segment index
   off / SEG_SIZE is below SEGS_MAX. *)
fn arena_off(off: I64):<!ref> [v:int | v >= ~1; v < ARENA_SPAN] llint(v) =
    if off < 0LL then
        0LL - 1LL
    else if off >= k_reserve() then
        0LL - 1LL
    else
        off

(* The arena offset of an address, ~1 outside the reservation (the reservation stays 0 unless the
   arena came up, so every address is outside while it is off). *)
fn ptr_off(p: ptr):<!ref> [v:int | v >= ~1; v < ARENA_SPAN] llint(v) = arena_off(k_ptr_off(p))

(* ---- size classes: 16..128 step 16, then four per doubling up to 32 KB ---- *)
(* A quarter of the doubling g starts at: 128 << g over 4. *)
fn doubling_quarter(g: natLt(8)):<> [q:int | 32 <= q; q <= 4096] int(q) =
    if g < 1 then
        32
    else if g < 2 then
        64
    else if g < 3 then
        128
    else if g < 4 then
        256
    else if g < 5 then
        512
    else if g < 6 then
        1024
    else if g < 7 then
        2048
    else
        4096

(* The class k of the four between p and 2p (p = 4q): p + (k + 1) * q. *)
fn doubling_step{q:int | 32 <= q; q <= 4096}(
    q: int(q),
    k: natLt(4)
):<> [v:int | 16 <= v; v <= SMALL_BYTES] int(v) =
    if k < 1 then
        q * 5
    else if k < 2 then
        q * 6
    else if k < 3 then
        q * 7
    else
        q * 8

(* The bytes of a block of class c, the same table kernel.cats used to hold: computed, so no
   cell stands between the class and its size. *)
fn class_size{c:nat | c < NCLASS}(c: int(c)):<> [v:int | 16 <= v; v <= SMALL_BYTES] int(v) =
    if c < 8 then
        (c + 1) * 16
    else let
        val d = c - 8
        prval () = quotient_lt{c - 8}{4}{8,32}(mul_make{8,4}())
    in
        doubling_step(doubling_quarter(d / 4), d % 4)
    end

(* The first class from c on that holds a small block of size bytes. *)
fun smallest_fit{c:nat | c < NCLASS} .<NCLASS-c>. (c: int c, size: natLte(SMALL_BYTES)):<> cls =
    if c >= NCLASS - 1 then
        c
    else if class_size(c) < size then
        smallest_fit(c + 1, size)
    else
        c

fun fill_class_of{i:nat | i <= CLASS_INDEX} .<CLASS_INDEX-i>. (i: int i, c: cls):<!wrt> void =
    if i < CLASS_INDEX then let
        val c = smallest_fit(c, i * 16)
        val () = k_set_class_of(i, c)
    in
        fill_class_of(i + 1, c)
    end else
        ()

fn build_classes():<!wrt> void = fill_class_of(0, 0)

(* The class of a small request. A size of 0 or less rounds, as C divides, to step 0, whose class is
   the first. *)
fn class_for{v:int | v <= SMALL_BYTES}(size: llint(v)):<!ref> cls =
    if size <= 0LL then
        0
    else let
        val i = int_of_llint((size + 15LL) / 16LL)
    in
        if i < CLASS_INDEX then
            k_class_of(i)
        else
            NCLASS - 1
    end

(* ---- reservation ---- *)
(* The largest whole number of segments in x bytes, as bytes: x less its remainder. *)
fn seg_floor{x:nat | x <= ARENA_SPAN}(x: llint(x)):<> [p:nat | p <= x] llint(p) = let
    prval [q:int,r:int] pdm = divmod_istot{x,SEG_BYTES}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval () = mul_elim(pq)
in
    llint_mul{q,SEG_BYTES}(x / SEG_SIZE, SEG_SIZE)
end

(* At most the largest reservation. *)
fn reserve_min{a:nat}(a: llint(a)):<> Reserve = if a < DEFAULT_RESERVE then a else DEFAULT_RESERVE

(* min(RAM/4, the limit); 2 GiB when the system does not tell its memory. *)
fn reserve_auto():<!ref> Reserve = let
    val phys = memory_of_machine()
in
    if phys > 0LL then
        reserve_min(phys / 4LL)
    else
        reserve_min(2147483648LL)
end

(* The configured cap when it can hold the first commit (its type keeps it at most the limit),
   else the automatic size; whole segments. *)
fn reserve_bytes(cap: [c:nat | c <= ARENA_SPAN] llint(c)):<!ref> Reserve =
    if cap >= INITIAL_COMMIT then
        seg_floor(cap)
    else
        seg_floor(reserve_auto())

fn enabled():<!ref> bool = k_enabled() <> 0

(* The reservation as its two cells state it: reserve is what k_reserve gave. *)
fn arena_range{r:nat}(reserve: llint(r)):<!ref> MemoryRange(r) =
    @{start = k_off_ptr(0LL), bytes = reserve}

(* The bytes from an address to the next segment boundary. One in the upper half of the address space
   reads below 0: its distance from there is its own size. *)
fn boundary_gap(address: I64):<> [g:nat | g < SEG_BYTES] llint(g) =
    if address >= 0LL then let
        val past = address % SEG_SIZE
    in
        if past > 0LL then SEG_SIZE - past else 0LL
    end else let
        val gap = (0LL - (address + 1LL)) % SEG_SIZE + 1LL
    in
        if gap < SEG_SIZE then gap else 0LL
    end

(* The r bytes from the first segment boundary of a range that is one segment longer. The arena has no
   base yet, so the distance of the range's start from it is its address. *)
fn segments_within{r:nat}(
    whole: MemoryRange(r + SEG_BYTES),
    reserve: llint(r)
):<!ref> MemoryRange(r) = let
    val gap = boundary_gap(k_ptr_off(whole.start))
in
    @{start = add_ptr_bsz(whole.start, i2sz(int_of_llint(gap))), bytes = reserve}
end

(* Whether the first commit of the reservation was given: the arena then stands on it. *)
fn arena_stand{r:int | ARENA_FIRST <= r; r <= ARENA_SPAN}(
    pf: !ArenaHeld(LOCK_COMMIT) | range: MemoryRange(r)
):<!ref,!wrt> [b:bool] MemoryAnswer(b) = let
    val answer = memory_commit(range, 0LL, INITIAL_COMMIT)
    val () =
        case+ answer of
        | MemoryGiven() => let
                val () = memory_prefer_large_pages(range, 0LL, INITIAL_COMMIT)
                val () = k_set_base(range.start)
                val () = k_set_reserve(range.bytes)
                val () = k_set_committed(pf | INITIAL_COMMIT)
            in
                k_set_enabled(1)
            end
        | MemoryRefused() => ()
in
    answer
end

(* Without a reservation, or without its first commit, the arena stays off: libc serves every request. *)
fn arena_open{r:int | ARENA_FIRST <= r; r <= ARENA_SPAN}(
    pf: !ArenaHeld(LOCK_COMMIT) | reserve: llint(r)
):<!ref,!wrt> void = let
    (* One segment more, so that the base can be at a segment boundary. *)
    var kept: MemoryRange(r + SEG_BYTES)?
in
    case+ memory_reserve(reserve + SEG_SIZE, kept) of
    | MemoryGiven() => let
            prval () = opt_unsome(kept)
            val whole = kept
        in
            case+ arena_stand(pf | segments_within(whole, reserve)) of
            | MemoryGiven() => ()
            | MemoryRefused() => memory_release(whole)
        end
    | MemoryRefused() => let
            prval () = opt_unnone(kept)
        in
        end
end

fn arena_init(pf: !ArenaHeld(LOCK_COMMIT) | c: ArenaConfig):<!ref,!wrt> void = let
    val () = k_set_opened(pf | 1)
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
        else
            arena_open(pf | reserve)
    end
end

(* What the prefault thread runs: its word is the size of the first commit (prefault_start). *)
fn arena_populate(bytes: ptr):<!ref,!wrt> ptr = let
    val n = k_ptr_word(bytes)
    val reserve = k_reserve()
    val () =
        if n < 0LL then
            ()
        else if n <= reserve then
            memory_make_resident(arena_range(reserve), 0LL, n)
        else
            ()
in
    the_null_ptr
end

implement arena_config_default() =
    @{enabled = true, reserve_cap = ARENA_RESERVE_AUTO, prefault = true}

(* Prefault without blocking startup, on a thread of its own: contents are kept. *)
fn prefault_start(c: ArenaConfig):<!ref,!wrt> void =
    if c.prefault andalso enabled() then (
        case+ thread_start_detached(arena_populate, k_word_ptr(INITIAL_COMMIT)) of
        | ThreadStarted() => ()
        (* each page then comes when it is first used *)
        | ThreadRefused() => ()
    ) else
        ()

(* Opens the arena with c unless it is open; whether this call opened it. The opener works under
   LOCK_COMMIT, so a thread that comes meanwhile waits for it there, and a thread that has been
   through here once sees everything the opening wrote (AnthArenaOpened in kernel.cats, never written
   again): the lock orders it. *)
fn open_once(c: ArenaConfig):<!ref,!wrt> bool = let
    val (pf | ()) = k_commit_lock()
    val first = k_opened(pf | ) = 0
    val () = if first then arena_init(pf | c) else ()
    val () = k_commit_unlock(pf | )
    val () = if first then prefault_start(c) else ()
in
    first
end

(* Whether this call opened it or another one did, it is open now. *)
implement arena_start_init() =
    if open_once(arena_config_default()) then
        ()
    else
        ()

implement arena_configure(c) = open_once(c)

(* The calling thread may read what the opening wrote. Its own heap index is the evidence: a thread
   gets a heap (first_heap) only after it has been through open_once, so with one no shared cell is
   read here. Without one it goes through the lock. A block's address needs no such step (release,
   usable, resize): the thread that got the block has been through, and handing the block over orders
   the two threads. *)
fn ensure_init():<!ref,!wrt> void =
    if k_tls_heap() > 0 then
        ()
    else
        arena_start_init()

fn in_arena(p: ptr):<!ref> bool = ptr_off(p) >= 0LL

(* The segment of an arena offset: below SEGS_MAX, as the offset lies below the segment table. *)
fn seg_at{v:nat | v < ARENA_SPAN}(off: llint(v)):<> seg = let
    prval () = quotient_lt{v}{SEG_BYTES}{SEGS_MAX,ARENA_SPAN}(mul_make{SEGS_MAX,SEG_BYTES}())
in
    int_of_llint(off / SEG_SIZE)
end

(* The segment holding arena offset `off`, or ~1 outside the reservation. *)
fn seg_of(off: I64):<!ref> maybe_seg = let
    val o = arena_off(off)
in
    if o < 0LL then ~1 else seg_at(o)
end

(* The page of an arena offset: below PAGES, as its place in the segment lies below SEG_SIZE. *)
fn page_of(off: Off):<> pg = let
    val [r:int] r = off % SEG_SIZE
    prval () = quotient_lt{r}{PAGE_BYTES}{PAGES,SEG_BYTES}(mul_make{PAGES,PAGE_BYTES}())
in
    int_of_llint(r / PAGE_SIZE)
end

(* ---- commit ---- *)
(* The next commit step from done: at most COMMIT_STEP and at most the room left below the
   reservation. *)
fn commit_step{r:int}(room: llint(r)):<> [s:int | s <= r; s <= 67108864] llint(s) =
    if room < COMMIT_STEP then room else COMMIT_STEP

fun commit_steps{k:nat} .<k>. (
    done: Reserve,
    target: llint,
    left: int k
):<!ref,!wrt> @(Reserve, bool) =
    if done >= target then
        @(done, true)
    else if left = 0 then
        @(done, false)
    else let
        val reserve = k_reserve()
        val range = arena_range(reserve)
        val step = commit_step(reserve - done)
    in
        if step <= 0LL then
            @(done, false)
        else
            case+ memory_commit(range, done, step) of
            | MemoryGiven() => let
                    val () = memory_prefer_large_pages(range, done, step)
                in
                    commit_steps(done + step, target, left - 1)
                end
            | MemoryRefused() => @(done, false)
    end

fn commit_to(target: llint):<!ref,!wrt> bool = let
    val (pf | ()) = k_commit_lock()
    val @(done, ok) = commit_steps(k_committed(pf | ), target, 2048)
    val () = k_set_committed(pf | done)
    val () = k_commit_unlock(pf | )
in
    ok
end

(* ---- span cache (large blocks and fresh segments), under LOCK_LARGE ---- *)
(* The segment a span-cache link (segment + 1) names; 0 and less name none. *)
fn link_seg{v:int}(v: int v):<> maybe_seg = if v > 0 then seg_in(v - 1) else ~1

(* The cache's one stop on a link or header it cannot trust: s names a segment (its header is
   wrong) or none (the link is). The process is stopped with the lock released. *)
fn cache_fault(pf: !ArenaHeld(LOCK_LARGE) | s: maybe_seg):<!wrt> @(maybe_seg, Span) = let
    val () = k_large_unlock(pf | )
    val () = arena_fault_die(
        if s >= 0 then
            FaultCachedHeader
        else
            FaultCachedLink
    )
    val (pf_again | ()) = k_large_lock()
    prval () = pf := pf_again
in
    @(~1, 0LL)
end

(* The cached segment a span-cache link names, with its span; ~1 for the end of the list. Links are
   segment + 1, so the zeroed root table reads as empty; a link is a C int (c_int_is_32_bits) of the
   root table or of a segment header. The header must carry the segment magic and a span the arena
   writes (whole segments up to SPAN_MAX). *)
fn list_seg{v:int}(pf: !ArenaHeld(LOCK_LARGE) | v: int v):<!ref,!wrt> @(maybe_seg, Span) =
    if v = 0 then
        @(~1, 0LL)
    else let
        val s = link_seg(v)
    in
        if s < 0 then
            cache_fault(pf | s)
        else if k_seg_magic(s) <> SEG_MAGIC then
            cache_fault(pf | s)
        else let
            val span = k_seg_span(s)
        in
            if span < 0LL then
                cache_fault(pf | s)
            else if span > 68721573888LL then
                cache_fault(pf | s)
            else
                @(s, span)
        end
    end

(* (best, its span, its predecessor) among spans of at least `want` bytes. *)
fun best_span{k:nat} .<k>. (
    pf: !ArenaHeld(LOCK_LARGE) | cur: maybe_seg,
    cur_span: Span,
    prev: maybe_seg,
    want: llint,
    best: maybe_seg,
    best_bytes: Span,
    best_prev: maybe_seg,
    left: int k
):<!ref,!wrt> @(maybe_seg, Span, maybe_seg) =
    if left = 0 then
        @(best, best_bytes, best_prev)
    else if cur < 0 then
        @(best, best_bytes, best_prev)
    else let
        val better = cur_span >= want andalso (best < 0 orelse cur_span < best_bytes)
        val @(next, next_span) = list_seg(pf | int_of_llint(llint_of_any_int(k_seg_next(pf | cur))))
    in
        if better then
            best_span(pf | next, next_span, cur, want, cur, cur_span, prev, left - 1)
        else
            best_span(pf | next, next_span, cur, want, best, best_bytes, best_prev, left - 1)
    end

fn pop_span(
    pf: !ArenaHeld(LOCK_LARGE) | b: bucket,
    want: llint
):<!ref,!wrt> @(maybe_seg, Span) = let
    val @(head, head_span) = list_seg(pf | int_of_llint(llint_of_any_int(k_large_free(pf | b))))
    val @(found, span, prev) = best_span(pf | head, head_span, ~1, want, ~1, 0LL, ~1, SEGS_MAX)
in
    if found < 0 then
        @(~1, 0LL)
    else let
        val rest = k_seg_next(pf | found)
        val () =
            if prev >= 0 then
                k_seg_set_next(pf | prev, rest)
            else
                k_set_large_free(pf | b, rest)
    in
        @(found, span)
    end
end

fun pop_bigger{b:nat | b <= BUCKETS + 1} .<BUCKETS+1-b>. (
    pf: !ArenaHeld(LOCK_LARGE) | b: int b,
    want: llint
):<!ref,!wrt> @(maybe_seg, Span) =
    if b <= BUCKETS then let
        val @(s, span) = pop_span(pf | b, want)
    in
        if s >= 0 then
            @(s, span)
        else
            pop_bigger(pf | b + 1, want)
    end else
        @(~1, 0LL)

(* The bucket of a span of `segments` segments: its own up to BUCKETS, else the unsorted bucket 0. *)
fn exact_bucket{v:nat}(segments: llint(v)):<> bucket =
    if segments <= 64LL then
        int_of_llint(segments)
    else
        0

(* The bucket of the next bigger span size; the unsorted bucket 0 at the top of the buckets (pop_larger
   asks only for sizes below it). *)
fn bigger_bucket{v:nat}(segments: llint(v)):<> bucket = let
    val b = exact_bucket(segments)
in
    if b < BUCKETS then b + 1 else 0
end

fn pop_exact{v:nat}(
    pf: !ArenaHeld(LOCK_LARGE) | segments: llint(v),
    want: llint
):<!ref,!wrt> @(maybe_seg, Span) =
    if segments <= 64LL then
        pop_span(pf | exact_bucket(segments), want)
    else
        @(~1, 0LL)

fn pop_larger{v:nat}(
    pf: !ArenaHeld(LOCK_LARGE) | segments: llint(v),
    want: llint
):<!ref,!wrt> @(maybe_seg, Span) =
    if segments < 64LL then
        pop_bigger(pf | bigger_bucket(segments), want)
    else
        @(~1, 0LL)

(* The cached span for a request: the exact size, and for SpanAtLeast the smallest bigger one,
   then the unsorted bucket. *)
fn pop_cached{v:nat}(
    pf: !ArenaHeld(LOCK_LARGE) | segments: llint(v),
    fit: SpanFit,
    want: llint
):<!ref,!wrt> @(maybe_seg, Span) = let
    val @(first, span) = pop_exact(pf | segments, want)
in
    if first >= 0 then
        @(first, span)
    else
        case+ fit of
        | SpanExact() => @(first, span)
        | SpanAtLeast() => let
                val @(more, more_span) = pop_larger(pf | segments, want)
            in
                if more >= 0 then
                    @(more, more_span)
                else
                    pop_span(pf | 0, want)
            end
end

(* Reuse a cached span first: exact size, else (for large blocks) the
   smallest bigger one, keeping its full span so it returns to its own bucket
   later; otherwise bump the reservation. (segment, span bytes, source), segment ~1 on failure. *)
fn span_take{n:int | 1 <= n; n <= 32769}(
    segments: llint(n),
    fit: SpanFit
):<!ref,!wrt> @(maybe_seg, Span, SpanSource) = let
    val want = segments * SEG_SIZE
    val (pf | ()) = k_large_lock()
    val @(s, span) = pop_cached(pf | segments, fit, want)
    val () = k_large_unlock(pf | )
in
    if s >= 0 then
        @(s, span, SpanCached)
    else let
        (* An offset outside the reservation leaves no room for the span: a failure, as the
               test against the reservation below. *)
        val offset = arena_off(k_next_add(want))
    in
        if offset < 0LL then
            @(~1, 0LL, SpanFresh)
        else if offset + want > k_reserve() then
            @(~1, 0LL, SpanFresh)
        else if not(commit_to(offset + want)) then
            @(~1, 0LL, SpanFresh)
        else
            @(seg_at(offset), want, SpanFresh)
    end
end

fn large_release(s: seg):<!ref,!wrt> void = let
    (* A span below 0 is not one the arena writes: its segment goes to the unsorted bucket 0, as
       a span past the buckets does. *)
    val span = k_seg_span(s)
    val b =
        if span < 0LL then
            0
        else
            exact_bucket(span / SEG_SIZE)
    val (pf | ()) = k_large_lock()
    val () = k_seg_set_next(pf | s, k_large_free(pf | b))
    val () = k_set_large_free(pf | b, s + 1)
in
    k_large_unlock(pf | )
end

(* ---- heaps ---- *)
fn adopt_abandoned():<!ref,!wrt> maybe_hid = let
    val (pf | ()) = k_abandoned_lock()
    val n = k_abandoned_count(pf | )
    val h: maybe_hid =
        if n > 0 then let
            val () = k_set_abandoned_count(pf | n - 1)
        in
            k_abandoned(pf | n - 1)
        end else
            ~1
    val () = k_abandoned_unlock(pf | )
in
    h
end

(* A finished thread leaves its heap (free lists, segments, pending remote frees) to the next thread
   that starts. LOCK_ABANDONED orders the two owners: all the first one wrote to the heap comes
   before it leaves the heap here, and the next one touches the heap only after it took it from here.
   The threads that free the heap's blocks meanwhile do not care who owns it: they put them on its
   remote list under the heap's own lock, and both stay with the heap, so no block is lost.
   The thread's heap index goes first: a key destructor that runs later in this thread and allocates
   gets a heap of its own (heap), left behind in the next round of destructors, and frees the blocks
   of the heap it left as any other thread does. *)
implement arena_heap_abandon(value) = let
    (* the key's value is heap + 1; 0 or less names none *)
    val link = k_ptr_word(value)
    val h = (
        if link < 1LL then
            ~1
        else if link <= llint_of(HEAPS) then
            int_of_llint(link) - 1
        else
            ~1
    ): maybe_hid
in
    if h < 0 then
        ()
    else let
        val () = k_tls_set_heap(0)
        val (pf | ()) = k_abandoned_lock()
        val n = k_abandoned_count(pf | )
        val () =
            if n < HEAPS then let
                val () = k_set_abandoned(pf | n, h)
            in
                k_set_abandoned_count(pf | n + 1)
            end else
                ()
    in
        k_abandoned_unlock(pf | )
    end
end

fn fresh_heap():<!wrt> maybe_hid = let
    val fresh = hid_in(k_heap_count_add())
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

fn heap_source(adopted: maybe_hid):<!wrt> maybe_hid = if adopted >= 0 then adopted else fresh_heap()

fn heap_create():<!ref,!wrt> maybe_hid = let
    val h = heap_source(adopt_abandoned())
    val () =
        if h >= 0 then
            k_key_set(k_word_ptr(llint_of(h + 1)))
        else
            ()
in
    h
end

fn current_heap():<!ref> maybe_hid = k_tls_heap() - 1

fn first_heap():<!ref,!wrt> maybe_hid = let
    val created = heap_create()
    val () = k_tls_set_heap(created + 1)
in
    created
end

implement arena_first_heap() = first_heap()

fn heap():<!ref,!wrt> maybe_hid = let
    val h = current_heap()
in
    if h >= 0 then h else first_heap()
end

(* The stop where a small block has no class: the program does not go on to use the one it answers. *)
fn class_fault(f: ArenaFault):<!wrt> cls = let
    val () = arena_fault_die(f)
in
    0
end

(* A small block's class, after checking that `p` lies in a small segment
   page with a class: anything else is a corrupted free list. *)
fn page_class(s: seg, off: Off):<!ref,!wrt> cls = let
    (* The class byte of a page header, a C int (c_int_is_32_bits) of memory next to user blocks. *)
    val c = int_of_llint(llint_of_any_int(k_seg_class(s, page_of(off))))
in
    if c >= NCLASS then
        class_fault(FaultUnclassedPage)
    else if c < 0 then
        0 (* clamp: a header byte below 0 is not one the arena writes; read as the first class *)
    else
        c
end

(* The class of a small block at arena offset off (~1 outside the reservation), after checking that
   it lies in the arena and that its segment is a small one. *)
fn small_class{v:int | v >= ~1; v < ARENA_SPAN}(off: llint(v)):<!ref,!wrt> cls = let
    val small = (
        if off >= 0LL then (
            if k_seg_kind(seg_at(off)) = SEG_SMALL then
                true
            else
                false
        ) else
            false
    ): [b:bool | ~b || v >= 0] bool(b)
in
    if small then
        page_class(seg_at(off), off)
    else
        class_fault(
            if off < 0LL then
                FaultSmallOutside
            else
                FaultSmallKind
        )
end

(* The same for a block a remote free list links to: the link lies in block memory, so it is checked
   against the reservation first. *)
fn validate_small(p: ptr):<!ref,!wrt> cls = small_class(ptr_off(p))

fn push_free(h: hid, c: cls, p: ptr):<!ref,!wrt> void = let
    val () = k_block_set_next(p, k_heap_free(h, c))
in
    k_heap_set_free(h, c, p)
end

(* A remote free list longer than this is not one the arena can hold: it loops (a block
   freed twice). Reaching it is a visible arena_fault_die, never a list cut short in silence. *)
macdef DRAIN_BLOCK_LIMIT = 1073741824

fun drain_list_with_limit{f:nat} .<f>. (left: int f, h: hid, p: ptr):<!ref,!wrt> void =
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

fn drain_list(h: hid, p: ptr):<!ref,!wrt> void = drain_list_with_limit(DRAIN_BLOCK_LIMIT, h, p)

(* The whole remote list, taken out of the heap; it is the owner's from then on. *)
fn remote_take(h: hid):<!ref,!wrt> ptr = let
    val (pf | ()) = k_heap_lock(h)
    val list = k_heap_remote(pf | h)
    val () = k_heap_set_remote(pf | h, the_null_ptr)
    val () = k_heap_unlock(pf | h)
in
    list
end

fn drain_remote(h: hid):<!ref,!wrt> void = drain_list(h, remote_take(h))

fn pop_free(h: hid, c: cls):<!ref,!wrt> ptr = let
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

fun mark_pages{i:nat | i <= PAGES} .<PAGES-i>. (s: seg, i: int i):<!wrt> void =
    if i < PAGES then let
        val () = k_seg_set_class(s, i, CLASS_NONE)
    in
        mark_pages(s, i + 1)
    end else
        ()

fn fresh_segment(h: hid):<!ref,!wrt> bool = let
    val @(s, _, _) = span_take(1LL, SpanExact)
in
    if s < 0 then
        false
    else let
        val () = k_seg_reset(s)
        val () = k_seg_set_magic(s, SEG_MAGIC)
        val () = k_seg_set_kind(s, SEG_SMALL)
        val () = k_seg_set_owner(s, h)
        val () = k_seg_set_span(s, SEG_SIZE)
        val () = mark_pages(s, 0)
        val () = k_heap_set_segment(h, s)
        val () = k_heap_set_next_page(h, 1) (* page 0 holds the header *)
        val () = k_heap_set_segments(h, count64_add(k_heap_segments(h), 1LL))
    in
        true
    end
end

(* The bytes of whole blocks of `size` in one page, (PAGE_SIZE / size) * size: the page less its
   remainder. *)
fn page_blocks{z:int | 16 <= z; z <= SMALL_BYTES}(
    size: int(z)
):<> [v:nat | v <= PAGE_BYTES] llint(v) = PAGE_SIZE - PAGE_SIZE % llint_of(size)

fn new_page(h: hid, c: cls):<!ref,!wrt> bool =
    if k_heap_next_page(h) >= PAGES andalso not(fresh_segment(h)) then
        false
    else let
        val s = k_heap_segment(h)
        val page = k_heap_next_page(h)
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
            val start = seg_offset(s) + llint_of(page) * PAGE_SIZE
            val () = k_heap_set_bump(h, c, start)
            val () = k_heap_set_bump_end(h, c, start + page_blocks(class_size(c)))
        in
            true
        end
    end

fn bump_take(h: hid, c: cls):<!ref,!wrt> ptr = let
    val b = k_heap_bump(h, c)
in
    if b < k_heap_bump_end(h, c) then let
        val () = k_heap_set_bump(h, c, b + llint_of(class_size(c)))
    in
        k_off_ptr(b)
    end else
        the_null_ptr
end

fn small_alloc(h: hid, c: cls):<!ref,!wrt> ptr = let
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

(* The segments of a block of `size` bytes after its header page: at least one, and for a size up
   to the table span one past its segments. *)
fn block_segments{z:nat | z <= ARENA_SPAN}(
    size: llint(z)
):<> [n:int | 1 <= n; n <= 32769] llint(n) = let
    prval () = quotient_lt{PAGE_BYTES
        + z
        + SEG_BYTES
        - 1}{SEG_BYTES}{32770,68723671040}(mul_make{32770,SEG_BYTES}())
in
    (PAGE_SIZE + size + SEG_SIZE - 1LL) / SEG_SIZE
end

(* Whether the span at s takes 4 KiB pages already. A fresh one does not, and its header is not read:
   that would touch its first page. The byte lies in memory next to user blocks: any value but the one
   large_alloc writes for small pages reads as a span not told yet, and telling it again is harmless. *)
fn has_small_pages(s: seg, source: SpanSource):<!ref> bool =
    case+ source of
    | SpanFresh() => false
    | SpanCached() => k_seg_class(s, 0) = SPAN_PAGES_SMALL

(* The span at s takes 4 KiB pages from now on. The span of a cached segment was read from its header, in
   memory next to user blocks: one that passes the reservation is no span the arena made. *)
fn tell_small_pages(s: seg, span: Span):<!ref,!wrt> void = let
    val reserve = k_reserve()
    val offset = seg_offset(s)
in
    if offset + span <= reserve then
        memory_prefer_small_pages(arena_range(reserve), offset, span)
    else
        arena_fault_die(FaultCachedHeader)
end

fn large_alloc(h: maybe_hid, size: ArenaSize):<!ref,!wrt> ptr = let
    val segments = block_segments(size)
    val @(s, span, source) = span_take(segments, SpanAtLeast)
in
    if s < 0 then
        the_null_ptr
    else let
        (* A block that fills a small part of its span keeps 4 KiB pages (set before the header is first touched):
       a 2 MiB huge page would make the whole span resident. *)
        val told = has_small_pages(s, source)
        val tell = not(told) andalso size + PAGE_SIZE < span / 2LL
        val () = if tell then tell_small_pages(s, span) else ()
        val () = k_seg_set_magic(s, SEG_MAGIC)
        val () = k_seg_set_kind(s, SEG_LARGE)
        val () = k_seg_set_owner(s, h)
        val () = k_seg_set_span(s, span)
        val () = k_seg_set_usable(s, span - PAGE_SIZE)
        val () = k_seg_set_class(
            s,
            0,
            if told orelse tell then
                SPAN_PAGES_SMALL
            else
                SPAN_PAGES_ANY
        )
        val () =
            if h >= 0 then
                k_heap_set_segments(h, count64_add(k_heap_segments(h), 1LL))
            else
                ()
    in
        k_off_ptr(seg_offset(s) + PAGE_SIZE)
    end
end

fn libc_fallback(size: I64):<!wrt> ptr = let
    val () = k_libc_fallback_add()
in
    libc_malloc(if size > 0LL then size else 1LL)
end

(* A block the arena serves: small ones from the calling thread's heap (with no heap, a span), a
   size above SMALL_MAX from a span. The size is below the table span (alloc). *)
fn alloc_in(h: maybe_hid, size: ArenaSize):<!ref,!wrt> ptr =
    if size > SMALL_MAX then
        large_alloc(h, size)
    else if h >= 0 then
        small_alloc(h, class_for(size))
    else
        large_alloc(h, size)

(* A size below 0 (a size_t from 2^63 up) or above the table span is no block any reservation holds:
   libc answers it, as it answers a request the arena cannot meet. *)
fn alloc(size: I64):<!ref,!wrt> ptr = let
    val () = ensure_init()
in
    if not(enabled()) then
        libc_fallback(size)
    else if size < 0LL then
        libc_fallback(size)
    else if size > 68719476736LL then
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

fn usable(p: ptr):<!ref,!wrt> I64 =
    if ptr_is_null(p) then
        0LL
    else let
        val off = ptr_off(p)
    in
        if off < 0LL then
            0LL
        else let
            val s = seg_at(off)
        in
            if k_seg_kind(s) = SEG_LARGE then
                k_seg_usable(s)
            else
                llint_of(class_size(small_class(off)))
        end
    end

(* Puts a freed block on the remote list of its owner heap. *)
fn remote_push(owner: hid, p: ptr):<!ref,!wrt> void = let
    val (pf | ()) = k_heap_lock(owner)
    val () = k_block_set_next(p, k_heap_remote(pf | owner))
    val () = k_heap_set_remote(pf | owner, p)
in
    k_heap_unlock(pf | owner)
end

(* Statistics tag of a freed block for arena_freed_slot: the owner thread's
   slot + 1 when another thread owns the heap, else 0. *)
fn foreign_slot(owner: maybe_hid, self: maybe_hid):<!ref> natLte(STATS_SLOTS) =
    if owner < 0 then
        0
    else if owner = self then
        0
    else
        k_heap_owner_slot(owner)

(* A block of a large segment goes back to the span cache. *)
fn release_large(s: seg, owner: maybe_hid):<!ref,!wrt> void = let
    val () = k_tls_set_freed_slot(foreign_slot(owner, current_heap()))
in
    large_release(s)
end

(* A block of a small segment goes back to its owner heap: onto its free list when the owner is the
   calling thread, else onto the owner's remote list. *)
fn release_small(s: seg, off: Off, p: ptr, owner: maybe_hid):<!ref,!wrt> void = let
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
            k_heap_set_remote_frees(self, count64_add(k_heap_remote_frees(self), 1LL))
        else
            ()
    end
end

fn release(p: ptr):<!ref,!wrt> void =
    if ptr_is_null(p) then
        k_tls_set_freed_slot(0)
    else let
        val off = ptr_off(p)
    in
        if off < 0LL then let
            val () = k_tls_set_freed_slot(0)
        in
            libc_free(p)
        end else let
            val s = seg_at(off)
            val headed = k_seg_magic(s) = SEG_MAGIC
            (* Read next to the magic, in the same header; used only when the magic holds. *)
            val owner = hid_in(k_seg_owner(s))
        in
            if headed andalso k_seg_kind(s) = SEG_LARGE then
                release_large(s, owner)
            else if headed andalso k_seg_kind(s) = SEG_SMALL then
                release_small(s, off, p, owner)
            else
                arena_fault_die(
                    if headed then
                        FaultFreeKind
                    else
                        FaultFreeNoHeader
                )
        end
    end

(* Whether a block of `have` usable bytes keeps a request of `size`: it fits and fills more than
   half. A `have` below 0 (no size the arena writes) keeps nothing: no size is both at most it and
   above its half. *)
fn keeps(size: I64, have: I64):<> bool =
    if have < 0LL then
        false
    else
        size <= have andalso size > have / 2LL

fn resize(p: ptr, size: I64):<!ref,!wrt> ptr =
    if ptr_is_null(p) then
        alloc(size)
    else if not(in_arena(p)) then
        libc_realloc(p, size)
    else let
        val have = usable(p)
    in
        if keeps(size, have) then
            p
        else let
            val next = alloc(size)
        in
            if ptr_is_null(next) then
                next
            else let
                (* the address of next *)
                val _ = libc_memcpy(next, p, llmin(have, size))
                val () = release(p)
            in
                next
            end
        end
    end

(* ---- exported API ---- *)
implement arena_malloc(size) = alloc(k_size_lint(size))

fn zeroed_block(n: [v:nat | v <= SIZE_LIMIT] llint(v)):<!ref,!wrt> ptr = let
    val p = alloc(n)
in
    if ptr_isnot_null(p) then let
        (* the address of p *)
        val _ = libc_memset(p, 0, n)
    in
        p
    end else
        p
end

(* n * each, for n at most SIZE_LIMIT / each: at most SIZE_LIMIT (the quotient times the divisor
   does not pass the dividend). *)
fn product_within{n,e:int | n >= 0; e >= 1; n <= ndiv(SIZE_LIMIT,e)}(
    n: llint(n),
    each: llint(e)
):<> [v:nat | v <= SIZE_LIMIT] llint(v) = let
    prval [q:int,r:int] pdm = divmod_istot{SIZE_LIMIT,e}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval pn = mul_make{n,e}()
    prval () = mul_nat_nat_nat(pn)
    prval pd = mul_make{q - n,e}()
    prval () = mul_nat_nat_nat(pd)
    prval pall = mul_distribute2(pn, pd)
    prval () = mul_isfun(pall, pq)
in
    n * each
end

(* A zeroed block of count * size bytes; no block when the product passes PTRDIFF_MAX. A count or
   size from 2^63 up (below 0 as a long) has such a product with any other factor but 0. *)
fn zeroed(n: I64, each: I64):<!ref,!wrt> ptr =
    if n < 0LL then
        the_null_ptr
    else if each < 0LL then
        the_null_ptr
    else if each = 0LL then
        zeroed_block(0LL)
    else if n > SIZE_LIMIT_VALUE / each then
        the_null_ptr
    else
        zeroed_block(product_within(n, each))

implement arena_calloc(count, size) = zeroed(k_size_lint(count), k_size_lint(size))

implement arena_realloc(p, size) = resize(p, k_size_lint(size))

implement arena_free(p) = release(p)

implement arena_usable(p) = k_lint_size(usable(p))

(* Every ATS allocation is counted (heap_allocs) when the counters are on; off, the note returns at
   its first test. *)
extern fun arena_counting():<!ref> int = "mac#anth_k_perf_enabled"

(* Off (the app), the cost is one inlined load and branch; the call is made only while counting. *)
fn count_alloc():<!ntm,!ref,!wrt> void =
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

fn heap_tally(tally: HeapTally, i: hid):<!ref> Count64 =
    case+ tally of
    | TallySegments() => k_heap_segments(i)
    | TallyRemoteFrees() => k_heap_remote_frees(i)

(* Each heap's counter is a Count64, so the first i heaps sum to at most i * COUNT64_MAX. *)
typedef TallySum(i:int) = [a:nat | a <= i * COUNT64_MAX] llint(a)

fun heap_sum{i:nat | i <= HEAPS}{n:int | n <= HEAPS} .<HEAPS-i>. (
    tally: HeapTally,
    i: int i,
    n: int n,
    acc: TallySum(i)
):<!ref> TallySum(HEAPS) =
    if i < n then
        heap_sum(tally, i + 1, n, acc + heap_tally(tally, i))
    else
        acc

(* The heaps in use: the count passes the table when more threads asked than it holds. *)
fn heaps_used():<!ref> [n:int | n <= HEAPS] int(n) = let
    val n = k_heap_count()
in
    if n > HEAPS then HEAPS else n
end

fn heap_total(tally: HeapTally):<!ref> llint = heap_sum(tally, 0, heaps_used(), 0LL)

fn committed():<!ref,!wrt> Reserve = let
    val (pf | ()) = k_commit_lock()
    val level = k_committed(pf | )
    val () = k_commit_unlock(pf | )
in
    level
end

implement arena_stat(field) = let
    val () = ensure_init()
in
    if field = 0 then
        k_reserve()
    else if field = 1 then
        committed()
    else if field = 2 then
        heap_total(TallySegments)
    else if field = 3 then
        g0int2int_int_llint(heaps_used())
    else if field = 4 then
        heap_total(TallyRemoteFrees)
    else if field = 5 then
        k_libc_fallback()
    else
        g0int2int_int_llint(k_enabled())
end

implement arena_heap_address(heap) = let
    val h = hid_in(int_of_llint(llint_of_any_int(heap)))
in
    if h >= 0 then k_heap_address(h) else the_null_ptr
end

implement arena_heap_size() = k_heap_bytes()
