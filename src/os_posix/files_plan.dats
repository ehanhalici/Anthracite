#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "os/files.sats"
staload "os_posix/files_c.sats"
staload "os_posix/files_plan.sats"

implement call_fault(errno) =
    if errno = EINTR then
        FaultInterrupted()
    else
        FaultOther()

implement dir_fault(errno) =
    if errno = ENOENT then
        NoDirThere()
    else if errno = ENOTDIR then
        NoDirThere()
    else
        DirNotGiven()

implement entry_told(kind) =
    if kind = DT_DIR then
        DirNextSub()
    else if kind = DT_UNKNOWN then
        DirNextUnknown()
    else
        DirNextFile()

(* rwxrwxrwx and rw------- *)
macdef PERMISSION_BITS = 0777
macdef OWNER_READS_WRITES = 0600

implement copied_mode(mode) =
    g0uint_lor(g0uint_land(mode, i2u(PERMISSION_BITS)), i2u(OWNER_READS_WRITES))
