staload "mem.sats"
staload "ingress/ingress.sats"
staload "os/changes.sats"
staload "os/wake.sats"
staload "foundation/arith.sats"

(* ---- A watched directory tree ---------------------------------------------------

   A watcher tells of the changes other programs make below one directory, dot directories left out.
   A poll gives those since the last one, without waiting. Nothing here reads a file: the shell asks
   for what it needs. How the system is asked is its backend's (os/change_watch.sats). *)
staload WATCH = "os/change_watch.sats"

vtypedef Watcher = $WATCH.Watcher

(* A watcher that watches nothing and cannot tell of a change. *)
fun watcher_idle(): Watcher
(* A watcher of nothing yet; an idle one when the system gives none (logged). *)
fun ingress_watch_open(pf: !Ingress | ): Watcher
fun ingress_watch_close(w: Watcher): void
(* Has news when there are changes to poll. *)
fun ingress_watch_wake(w: !Watcher): Wake
(* Watches the tree at root instead of what was watched; an idle watcher has nothing to do. *)
fun ingress_watch_tree(pf: !Ingress | w: !Watcher >> _, root: !Buf): void
fun ingress_watch_poll(pf: !Ingress | w: !Watcher >> _): WatchRead
(* true when a poll tells of every change: the watcher is no idle one, a tree is watched and nothing
   has escaped since ingress_watch_tree. false means the files have to be asked. *)
fun ingress_watch_complete(w: !Watcher): bool

(* ---- The unsaved copies ----------------------------------------------------------

   Watches the folder of the unsaved copies (os fs_vfs_path), made if it is not there. *)
fun ingress_watch_copies(pf: !Ingress | w: !Watcher >> _): void
(* true when change (a path a poll gave) is the unsaved copy of the note at path, or the
   base kept beside that copy. *)
fun ingress_copy_of(path: !Buf, change: !Buf): bool
