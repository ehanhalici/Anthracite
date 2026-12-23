staload "mem.sats"
staload "ingress/ingress.sats"
staload "os/fs_buf.sats"
staload "foundation/arith.sats"

(* ---- A watched directory tree ---------------------------------------------------

   Every directory of a tree (dot directories left out) is watched with inotify; a poll
   decodes the changes since the last one, without waiting, and watches the directories that
   appeared. Nothing here reads a file: the shell asks for what it needs.

   The watcher owns its descriptor, a table of the watched directories and the bytes of their
   paths. The last field says whether something escaped it (a directory it could not watch or
   list to its end, or changes the kernel dropped). *)
stadef WATCH_LIMIT = 20000

(* A watched directory: the number the kernel gave its watch (~1 once the kernel dropped it), and
   where its path lies among the bytes of the paths. *)
typedef WatchEntry = @{
    wd = [w:int | w >= ~1] int(w),
    offset = Sz,
    length = Sz
}

(* c directories in an array of m slots, which grows by doubling. *)
datavtype WatchTable(c:int) =
    {l:addr}{m:nat | c <= m; m <= WATCH_LIMIT} WatchTableOf(c) of (
        arrayptr(WatchEntry, l, m),
        int(m),
        int(c)
    )

(* WatchTableFull: no directory more is watched; told once. WatchKernelFull: the kernel gives no
   watch more (fs.inotify.max_user_watches); told once too. *)
datatype WatchCover =
    | WatchAll
    | WatchMissedSome
    | WatchTableFull
    | WatchKernelFull

datavtype Watcher =
    {c:nat | c <= WATCH_LIMIT} WatcherOf of (FdRead, WatchTable(c), Buf, WatchCover)

(* The changed paths of one poll (the entry that was written, created, removed or moved),
   and whether the kernel dropped changes (then anything may have changed). *)
datavtype Changes(int) =
    | ChangesNil(0) of ()
    | {n:nat} ChangesCons(n + 1) of (Buf, Changes(n))

datavtype WatchRead =
    {n:nat} WatchReadOf of (Changes(n), int(n), bool)

fun changes_free{n:nat}(xs: Changes(n)): void

(* A watcher without a descriptor: it watches nothing and cannot tell of a change. *)
fun watcher_idle(): Watcher
(* A watcher of nothing; its descriptor is ~1 when inotify is not available (logged). *)
fun ingress_watch_open(pf: !Ingress | ): Watcher
fun ingress_watch_close(w: Watcher): void
fun ingress_watch_fd(w: !Watcher): FdRead
(* Watches the tree at root instead of what was watched; without a descriptor there is nothing to do. *)
fun ingress_watch_tree(pf: !Ingress | w: !Watcher >> _, root: !Buf): void
fun ingress_watch_poll(pf: !Ingress | w: !Watcher >> _): WatchRead
(* true when a poll tells of every change: inotify is there, a tree is watched and nothing
   has escaped since ingress_watch_tree. false means the files have to be asked. *)
fun ingress_watch_complete(w: !Watcher): bool

(* ---- The unsaved copies ----------------------------------------------------------

   Watches the folder of the unsaved copies (os fs_vfs_path), made if it is not there. *)
fun ingress_watch_copies(pf: !Ingress | w: !Watcher >> _): void
(* true when change (a path a poll gave) is the unsaved copy of the note at path, or the
   base kept beside that copy. *)
fun ingress_copy_of(path: !Buf, change: !Buf): bool
