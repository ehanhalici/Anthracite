#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os_linux/files_place.sats"

implement copies_folder() = "/dev/shm/anthracite"

implement has_numbered_calls() = true
