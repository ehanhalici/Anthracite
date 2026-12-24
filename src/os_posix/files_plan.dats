#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "os_posix/files_c.sats"
staload "os_posix/files_plan.sats"

implement call_fault(errno) =
    if errno = EINTR then
        FaultInterrupted()
    else
        FaultOther()

(* ".tmp" and the NUL. *)
macdef TEMP_SUFFIX_BYTES = 5

implement temp_path_of(path) = let
    val length = cstr_len(path)
in
    if length > TEMP_PATH_BYTES - TEMP_SUFFIX_BYTES then
        TempPathTooLong()
    else let
        var temp: Buf = buf_make(length + TEMP_SUFFIX_BYTES)
        val () = buf_push_cstr(temp, path)
        val () = buf_push_cstr(temp, ".tmp")
        val () = buf_terminate(temp)
    in
        TempPathOf(temp)
    end
end
