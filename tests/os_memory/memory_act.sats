(* What a program does to the files in memory: one kind of value for the calls of os/files.sats and for
   what the runner of a test lets another program do between them. Every change is noted in a journal,
   which the watchers read (os/change_watch.sats). *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "os/changes.sats"
staload "os_memory/memory_tree.sats"

(* The paths come first, in the order the words name them. A path that ends at a symbolic link means the
   link, but for ActWrites and ActKeeps. *)
datavtype MemoryAct =
    (* these bytes into the file that is there, which stays the same file; a new one when there is none *)
    | ActWrites of (Buf, Buf)
    (* a file of its own with these bytes under the name, whole at once, over a file or a link there *)
    | ActPuts of (Buf, Buf)
    | ActMakesDir of (Buf)
    (* what the link names, the link *)
    | ActLinks of (Buf, Buf)
    | ActRenames of (Buf, Buf)
    (* only to a name that is free *)
    | ActRenamesNew of (Buf, Buf)
    | ActSwaps of (Buf, Buf)
    | ActUnlinks of (Buf)
    | ActRemovesDir of (Buf)
    (* a regular file alone, to a name that is free *)
    | ActCopies of (Buf, Buf)
    | ActKeeps of (Buf, llint, SubSecond)

fun act_free(a: MemoryAct):<1> void

(* The paths of the changes, the latest first, numbered from 1 on. A journal holds JOURNAL_ROOM of them:
   the one after that empties it, and who had not read it by then has lost some. *)
macdef JOURNAL_ROOM = 1024

datavtype Noted(int) =
    | NotedNil(0) of ()
    | {n:nat} NotedCons(n + 1) of (Sz, Buf, Noted(n))

(* the changes held, how many, the number of the latest, the number of the last one dropped *)
datavtype Journal =
    {n:nat | n <= 1024} JournalOf of (Noted(n), int(n), Sz, Sz)

fun journal_make():<1> Journal
fun journal_free(j: Journal):<1> void
fun journal_latest(j: !Journal):<1> Sz
(* The changes numbered above since, and whether some of those were dropped. *)
fun journal_after(j: !Journal, since: Sz):<1> WatchRead

(* Whether it took effect: when it did not, nothing changed. *)
fun act_done(t: !Tree >> _, j: !Journal >> _, a: MemoryAct):<1> bool
