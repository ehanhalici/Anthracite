(* The watcher of a directory tree over inotify (os/change_watch.sats Watcher). Every directory of the tree
   has a watch of its own: the watcher owns the inotify descriptor and two tables of watched directories, and
   says whether something escaped it (a directory it could not watch or list to its end, changes the kernel
   dropped, or the root by another name). *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "os_posix/descriptor.sats"

stadef WATCH_LIMIT = 20000

(* A watched directory: the number the kernel gave its watch, and where its path lies among the bytes of
   the paths. The path named that directory when the entry was written; one that has left it since is
   told by a record that waits to be read. *)
typedef WatchEntry = @{
    wd = [w:nat] int(w),
    offset = Sz,
    length = Sz
}

(* c directories, without gaps, in an array of m slots, which grows by doubling; the bytes of their paths,
   those of entries that are gone among them, and the length from which these are cleared out. *)
datavtype WatchTable(c:int) =
    {l:addr}{m:nat | c <= m; m <= WATCH_LIMIT} WatchTableOf(c) of (
        arrayptr(WatchEntry, l, m),
        int(m),
        int(c),
        Buf,
        Sz
    )

vtypedef WatchedDirs = [c:nat | c <= WATCH_LIMIT] WatchTable(c)

(* WatchTableFull: no directory more is watched; told once. WatchKernelFull: the kernel gives no
   watch more (fs.inotify.max_user_watches); told once too. *)
datatype WatchCover =
    | WatchAll
    | WatchMissedSome
    | WatchTableFull
    | WatchKernelFull

(* The descriptor; the tree, its root first; what the path of the root goes through, asked for a change of
   its own name alone; the path a directory of the tree has just left, empty when there is none; and what is
   covered. *)
datavtype WatcherState =
    WatcherOf of (FdRead, WatchedDirs, WatchedDirs, Buf, WatchCover)
