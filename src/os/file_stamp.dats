#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "os/files.sats"
staload "os/file_stamp.sats"

implement file_stamp(path) = let
    val s = path_stamp(path)
in
    if s.exists then
        Some_vt(@{
            seconds = s.seconds,
            nanoseconds = s.nanoseconds,
            length = s.length,
            device = s.device,
            inode = s.inode
        })
    else
        None_vt()
end
