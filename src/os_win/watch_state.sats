(* The watcher of a directory tree over ReadDirectoryChangesW (os/change_watch.sats Watcher). Windows writes the changes
   below one open directory into a room of the program's while the program does other things, and sets the event of
   the watcher when there are some. *)
staload "mem.sats"
staload "os_win/handle.sats"

(* A read goes on: the system may write the room at l (os_win/change_watch_c.sats ReadRoom) at any moment, and the
   directory h is its to read. Both rights are in here, so neither the room can be touched or freed nor the directory closed before the read has ended. *)
absview ReadGoing(h:addr,l:addr)

(* The directory that is watched, how its path is written in what is told, and which one it is: its path may name another by
   now. missed says whether something escaped the watcher. *)
datatype WatchCover =
    | WatchAll
    | WatchMissedSome

typedef RootName = @{
    device = ullint,
    inode = ullint
}

datavtype WatchedTree =
    | {h:addr}{l:agz} TreeWatched of (ReadGoing(h, l) | ptr(h), ptr(l), Buf, RootName, WatchCover)
    | TreeNone of ()

(* The event is null for an idle watcher. *)
datavtype WatcherState =
    {e:agez} WatcherOf of (option_v(Held(e), e > null) | ptr(e), WatchedTree)
