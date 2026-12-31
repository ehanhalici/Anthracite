(* Where the unsaved copies of the notes are kept (os/files.sats vfs_path_of): in memory on a desktop, in the app's own
   folder on Android, which has no such place in memory. The backend of the desktop says which. *)
fun copies_folder():<1> string

(* Whether the two calls that are made by number, renameat2 and statx (files_c.sats), may be made at all. An Android
   before 11 ends the program that makes one instead of answering that it does not know it. *)
fun has_numbered_calls():<1> bool
