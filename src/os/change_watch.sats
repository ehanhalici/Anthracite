(* The watcher of a directory tree: it tells of the changes other programs make below one directory, dot
   directories left out. Implemented by the backend of the operating system (src/os_linux: inotify;
   src/os_win: ReadDirectoryChangesW).
   The program uses it through ingress/watch.sats, which asks for the capability. *)
staload "mem.sats"
staload "os/changes.sats"
staload "os/wake.sats"
#if defined(ANTHRACITE_OS_WIN)
#then
staload STATE = "os_win/watch_state.sats"
#else
staload STATE = "os_linux/watch_state.sats"

#endif

vtypedef Watcher = $STATE.WatcherState

(* A watcher that watches nothing and cannot tell of a change. *)
fun change_watch_idle(): Watcher
(* A watcher of nothing yet; an idle one when the system gives none (logged). *)
fun change_watch_open(): Watcher
fun change_watch_close(w: Watcher): void
(* Has news when there are changes to poll. *)
fun change_watch_wake(w: !Watcher): Wake
(* Watches the tree at root instead of what was watched; an idle watcher has nothing to do. *)
fun change_watch_tree(w: !Watcher >> _, root: !Buf): void
(* The changes since the last poll, without waiting. *)
fun change_watch_poll(w: !Watcher >> _): WatchRead
(* true when a poll tells of every change: the watcher is no idle one, a tree is watched and nothing
   has escaped since change_watch_tree. false means the files have to be asked. *)
fun change_watch_complete(w: !Watcher): bool
