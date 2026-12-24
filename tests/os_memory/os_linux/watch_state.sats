(* The watcher over the system in memory. The face (os/change_watch.sats) names the type of its state
   os_linux/watch_state.sats: a program built over the system in memory finds this file by that name,
   because its directory is asked before src (cmake/InfrastructureTests.cmake). *)
staload "mem.sats"
staload "foundation/arith.sats"

(* Whether every change below the root has been told since it is watched. *)
datatype WatchedAll =
    | WatchedWhole
    | WatchedPart

(* the path of the root as it was given (empty: nothing is watched yet), the number of its entry, the
   number of the last change that was polled *)
datavtype WatcherState =
    | WatcherIdle of ()
    | WatcherOf of (Buf, Sz, Sz, WatchedAll)
