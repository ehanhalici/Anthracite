(* What a watched directory tree tells: data, made by the watcher (os/change_watch.sats). *)
staload "mem.sats"

(* The changed paths of one poll (the entry that was written, created, removed or moved),
   and whether the system dropped changes (then anything may have changed). *)
datavtype Changes(int) =
    | ChangesNil(0) of ()
    | {n:nat} ChangesCons(n + 1) of (Buf, Changes(n))

datavtype WatchRead =
    {n:nat} WatchReadOf of (Changes(n), int(n), bool)

fun changes_free{n:nat}(xs: Changes(n)): void
