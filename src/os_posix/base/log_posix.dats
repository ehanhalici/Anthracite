(* The log line of os/diag.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "os/diag.sats"
staload "os_posix/base/log_c.sats"

implement diag_log_raw(lvl, file, line, tag, msg, det) = os_log(lvl, file, line, tag, msg, det)
