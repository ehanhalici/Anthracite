(* What a system calls the places of a person's files. Plain words: nothing is asked of the system here.
   Inside the program a path is UTF-8 with '/' between its parts (os/files.sats). *)
staload "mem.sats"

(* The environment variable that names the folder the settings of all programs are below, and the folder in it
   that holds one for each program: empty when it is that folder itself. *)
fun settings_variable():<> string
fun settings_folder():<> string

(* A path as a person wrote it becomes one as the program writes it: where '\' parts a path, each is a '/'. *)
fun path_as_written(path: !Buf):<!wrt> void
