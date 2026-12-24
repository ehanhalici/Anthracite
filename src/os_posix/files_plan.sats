(* What the file calls of files_*.dats are asked and what their answers mean, worked out without a call. *)
staload "mem.sats"
staload "os/files.sats"

(* Why a call failed, as far as anyone here asks (errno.h). *)
datatype CallFault =
    (* a signal cut the call short: nothing is wrong, it is asked again *)
    | FaultInterrupted
    | FaultOther

fun call_fault{e:int}(errno: int(e)):<> CallFault

(* Why a directory did not open: there is none at the path (nothing, or something else), or it could not
   be opened (no right to it, a failed read, no descriptor left). *)
datatype DirFault =
    | NoDirThere
    | DirNotGiven

fun dir_fault{e:int}(errno: int(e)):<> DirFault

(* What a listing says an entry is (d_type). *)
fun entry_told(kind: uint):<> DirNext

(* The mode of a copy: the permissions of the file copied from, without its other bits (set-user-ID and the
   like), and its owner may always read and write it. *)
fun copied_mode(mode: uint):<> uint

(* The file a save writes before it takes the name of the one it replaces: path with ".tmp" after it, as a
   C string. A path that leaves no room for it in TEMP_PATH_BYTES, its NUL among them, has none. *)
macdef TEMP_PATH_BYTES = 1024

datavtype TempPath =
    | TempPathOf of (Buf)
    | TempPathTooLong of ()

fun temp_path_of(path: string):<1> TempPath
