(* The watcher of a directory tree over inotify (os/change_watch.sats Watcher). Every directory of the tree
   has a watch of its own: the watcher owns the inotify descriptor, a table of the watched directories
   and the bytes of their paths. The last field says whether something escaped it (a directory it could
   not watch or list to its end, or changes the kernel dropped). *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "os_posix/descriptor.sats"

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

datavtype WatcherState =
    {c:nat | c <= WATCH_LIMIT} WatcherOf of (FdRead, WatchTable(c), Buf, WatchCover)
