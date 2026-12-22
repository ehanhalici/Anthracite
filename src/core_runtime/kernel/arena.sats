(* Process-wide allocator behind every ATS allocation (ATS_MEMALLOC_USER),
   implemented in ATS2 by core_runtime/kernel/arena.dats over the root cells
   and syscalls of kernel.cats. It never allocates itself.

   Layout: one large virtual reservation (min(RAM/4, 64 GB), or the configured
   reserve_cap), committed in big steps (first 100 MB with MADV_HUGEPAGE and a
   background prefault, then 64 MB), carved into 2 MB
   segments of 64 KB pages. Each thread owns its segments and keeps
   per-size-class free lists (40 classes up to 32 KB), so the fast path
   touches only thread-private cache lines. A block freed by another thread is
   put on its owner's remote list (under that heap's own lock, on a line of its
   own) and recycled by the owner later: allocating a small block and freeing an
   own one take no lock. Blocks above 32 KB are spans of whole segments, cached for reuse
   (exact size first, else the smallest bigger span). Memory is never returned
   to the OS while running. A finished thread's heap is adopted by the next
   new thread.

   Every block address read back from memory (free lists, remote lists,
   cached spans) is checked against the reservation and its segment header
   before use; a violated invariant aborts instead of corrupting memory.

   Configuration: the kernel reads no environment. The arena opens once, either
   through arena_configure (the shell: src/main.dats hands it the ArenaConfig that
   core_runtime/arena_config.sats reads from ANTHRACITE_ARENA, _ARENA_MAX and
   _ARENA_NO_PREFAULT through the Ingress door, before the first ATS allocation) or
   lazily at the first allocation with arena_config_default(). enabled = false routes
   everything to libc (comparison / diagnosis). *)
%{#
#include "core_runtime/kernel/kernel.cats"
%}

staload "core_runtime/kernel/thread_stats.sats"

(* The smallest reservation the arena opens with (its first commit, 100 MiB), the largest
   (64 GiB), and the cap that asks for the automatic size, min(RAM/4, ARENA_RESERVE_LIMIT). *)
macdef ARENA_RESERVE_MIN = 104857600LL
macdef ARENA_RESERVE_LIMIT = 68719476736LL
macdef ARENA_RESERVE_AUTO = 0LL

typedef ArenaConfig = @{
    enabled = bool, (* false: every allocation goes to libc *)
    (* ARENA_RESERVE_AUTO, or bytes in ARENA_RESERVE_MIN..ARENA_RESERVE_LIMIT *)
    reserve_cap = [v:nat | v <= 68719476736] llint(v),
    prefault = bool (* fault the first commit in on a background thread *)
}

(* On, automatic reservation, prefault on: what the arena opens with when the first
   allocation comes before arena_configure. A function, not a val: a module built with
   ATS_DYNLOADFLAG 0 never runs its top-level initialisers. *)
fun arena_config_default():<> ArenaConfig

(* Opens the arena with config when this call is the one that opens it: true. False when
   the arena was already open (or is being opened by another thread): config is not used.
   A reserve_cap below ARENA_RESERVE_MIN is not one the shell hands over (it rejects such
   values): the arena takes the automatic size. Its type keeps it at most the limit. It
   allocates nothing. *)
fun arena_configure(config: ArenaConfig):<!ref,!wrt> bool

fun arena_malloc(size: size_t):<!ntm,!ref,!wrt> ptr = "ext#anth_arena_malloc"
fun arena_calloc(count: size_t, size: size_t):<!ntm,!ref,!wrt> ptr = "ext#anth_arena_calloc"
fun arena_realloc(p: ptr, size: size_t):<!ntm,!ref,!wrt> ptr = "ext#anth_arena_realloc"
fun arena_free(p: ptr):<!ref,!wrt> void = "ext#anth_arena_free"
fun arena_usable(p: ptr):<!ref,!wrt> size_t = "ext#anth_arena_usable"
(* For the block the calling thread freed last: the statistics slot + 1 of
   the thread owning its heap when that is another thread, else 0 (own block,
   or a block outside the arena). Read right after the free, on the same
   thread; the free path already holds the segment header, so this costs no
   extra lookup. *)
fun arena_freed_slot():<!ref> natLte(STATS_SLOTS) = "ext#anth_arena_freed_slot"
(* The calling thread's statistics slot + 1 (thread_stats.dats, when it claims its row). *)
fun arena_set_owner_slot(
    slot: natLte(STATS_SLOTS)
):<!ntm,!ref,!wrt> void = "ext#anth_arena_set_owner_slot"
(* 0 reserved, 1 committed, 2 segments, 3 heaps, 4 remote frees, 5 libc fallbacks, 6 enabled. *)
fun arena_stat(field: int):<!ntm,!ref,!wrt> llint = "ext#anth_arena_stat"
fun arena_heap_address(heap: int):<> ptr = "ext#anth_arena_heap_address"
fun arena_heap_size():<> lint = "ext#anth_arena_heap_size"
(* Cold slow paths of the allocation fast path (first call, first use in a
   thread); kernel.cats declares them cold and out of line. *)
fun arena_start_init():<!ntm,!ref,!wrt> void = "ext#anth_arena_start_init"
fun arena_first_heap():<!ref,!wrt> int = "ext#anth_arena_first_heap"
(* pthread key destructor and prefault thread (C start routines). *)
fun arena_heap_abandon(value: ptr):<!ref,!wrt> void = "ext#anth_arena_heap_abandon"
fun arena_populate(bytes: ptr):<!wrt> ptr = "ext#anth_arena_populate"
(* ATS runtime hooks (ccomp/runtime/pats_ccomp_memalloc_user.h). *)
fun arena_hook_malloc(size: size_t):<!ntm,!ref,!wrt> ptr = "ext#atsruntime_malloc_user"
fun arena_hook_calloc(
    count: size_t,
    size: size_t
):<!ntm,!ref,!wrt> ptr = "ext#atsruntime_calloc_user"
fun arena_hook_realloc(p: ptr, size: size_t):<!ntm,!ref,!wrt> ptr = "ext#atsruntime_realloc_user"
fun arena_hook_free(p: ptr):<!ref,!wrt> void = "ext#atsruntime_mfree_user"
