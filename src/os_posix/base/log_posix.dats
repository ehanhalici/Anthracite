(* os/log_out.sats over the error stream of a POSIX system. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/log_out.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os_posix/base/log_c.sats"
#include "foundation/checked_ix.hats"

implement log_out_take() = let
    (* no error: the lock is always made, and never asked for by the thread that holds it *)
    val (held | _) = os_log_lock(LOG_MUTEX)
in
    (held | ())
end

implement log_out_give(held | ) = let
    (* no error: this thread holds the lock *)
    val _ = os_log_unlock(held | LOG_MUTEX)
in
end

implement log_out_is_terminal(held | ) = int_word(os_isatty(STDERR_FILENO)) = 1

(* A count beyond what was asked for is no count: nothing was written then. *)
implement log_out_write{l}{n,o,k}(held, bytes | start, count) = let
    val got = os_write_log{l}{n,o,k}(bytes | STDERR_FILENO, start, i2sz(count))
    val got = int_word(g0int2int_ssize_int(got))
in
    if got <= count then got else 0
end
