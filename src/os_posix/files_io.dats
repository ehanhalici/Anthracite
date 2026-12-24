#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "effect/need.sats"
staload "os/answers.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/files_c.sats"
staload "os_posix/files_io.sats"
staload "os_posix/files_plan.sats"
#include "foundation/checked_ix.hats"

(* The signals in a row after which a call is given up: none of them let it move a byte. *)
#define INTERRUPTIONS_MAX 4096

(* Whether the call that has just failed is asked again: a signal cut it short, and not for the
   INTERRUPTIONS_MAXth time in a row (left is empty then). *)
fn is_asked_again{b:nat}(left: Budget(b)):<!wrt> [r:bool | r == false || b > 0] bool(r) =
    case+ call_fault(int_word(errno_now)) of
    | FaultOther() => false
    | FaultInterrupted() => budget_left(left) > 0

(* What read and write answer, as an int: they are asked for at most SZ_MAX bytes. *)
fn moved(answer: ssize_t):<> [r:int] int(r) = int_word(g0int2int_ssize_int(answer))

(* The room of n bytes is at bytes: the two faces below hold the proof of it. *)
fun read_asked{d:nat}{n:pos}{b:nat} .<b>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    n: int(n),
    left: Budget(b)
):<!wrt> [r:int | r >= ~1] int(r) = let
    val got = moved(os_read(pf | fd, bytes, i2sz(n)))
in
    if got >= 0 then
        got
    else if is_asked_again(left) then
        read_asked(pf | fd, bytes, n, budget_spend(left))
    else
        ~1
end

implement fd_read(pf | fd, b, n) =
    read_asked(pf | fd, bufn_ptr(b), n, budget_make(INTERRUPTIONS_MAX))

implement fd_read_array(pf, at | fd, bytes, n) =
    read_asked(pf | fd, bytes, n, budget_make(INTERRUPTIONS_MAX))

(* The n bytes at bytes from the one numbered o on (the two faces below hold the proof of n). *)
fun write_rest{d:nat}{n:nat | n <= SZ_MAX}{o:nat | o <= n}{b:nat} .<n-o,b>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    o: int(o),
    n: int(n),
    left: Budget(b)
):<!wrt> Effected =
    if o >= n then
        EffectDone()
    else let
        val rest = n - o
        val got = moved(os_write(pf | fd, ptr_add<byte>(bytes, o), i2sz(rest)))
    in
        if got > rest then
            EffectFailed(IngressIoFailed())
        else if got > 0 then
            write_rest(pf | fd, bytes, o + got, n, budget_make(INTERRUPTIONS_MAX))
        else if got = 0 then
            (* a file that takes no byte and names no error: asking again would not end *)
            EffectFailed(IngressIoFailed())
        else if is_asked_again(left) then
            write_rest(pf | fd, bytes, o, n, budget_spend(left))
        else
            EffectFailed(IngressIoFailed())
    end

implement fd_write(pf | fd, b, n) =
    write_rest(pf | fd, bufn_ptr(b), 0, n, budget_make(INTERRUPTIONS_MAX))

implement fd_write_array(pf, at | fd, bytes, n) =
    write_rest(pf | fd, bytes, 0, n, budget_make(INTERRUPTIONS_MAX))

(* The bytes written so far are on the disk. *)
fun synced{d:nat}{b:nat} .<b>. (pf: !FdHeld(d) | fd: int(d), left: Budget(b)):<!wrt> Effected =
    if int_word(os_fsync(pf | fd)) = 0 then
        EffectDone()
    else if is_asked_again(left) then
        synced(pf | fd, budget_spend(left))
    else
        EffectFailed(IngressIoFailed())

implement fd_finish(pf | fd, written) = let
    val kept = (
        case+ written of
        | ~EffectDone() => synced(pf | fd, budget_make(INTERRUPTIONS_MAX))
        | ~EffectFailed(e) => EffectFailed(e)
    ): Effected
    (* asked once, a signal or not: the descriptor is gone and its number may be another file's by now *)
    val closed = int_word(os_close(pf | fd))
in
    case+ kept of
    | ~EffectDone() => zero_is_done(closed)
    | ~EffectFailed(e) => EffectFailed(e)
end

(* no action: the descriptor is gone either way *)
implement fd_close(pf | fd) = seen_int(int_word(os_close(pf | fd)))
