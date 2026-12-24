(* The watcher of a directory tree over ReadDirectoryChangesW (os/change_watch.sats Watcher). *)
datavtype WatcherState =
    WatcherOf of ()
