(* os/process.sats: what POSIX states of the running program; its command line and its memory are in
   os_linux/base/process_linux.dats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "os/process.sats"
staload "os/threads.sats"
staload "os_posix/base/process_c.sats"

implement environment_value(name) = os_getenv(name)

implement mono_ns() = monotonic_time()

implement pause_microseconds(us) = thread_pause(us)
