(* What the file calls of files_*.dats are asked and what their answers mean, worked out without a call. *)
staload "mem.sats"

(* Why a call failed, as far as anyone here asks (errno.h). *)
datatype CallFault =
    (* a signal cut the call short: nothing is wrong, it is asked again *)
    | FaultInterrupted
    | FaultOther

fun call_fault{e:int}(errno: int(e)):<> CallFault

(* The file a save writes before it takes the name of the one it replaces: path with ".tmp" after it, as a
   C string. A path that leaves no room for it in TEMP_PATH_BYTES, its NUL among them, has none. *)
macdef TEMP_PATH_BYTES = 1024

datavtype TempPath =
    | TempPathOf of (Buf)
    | TempPathTooLong of ()

fun temp_path_of(path: string):<1> TempPath
