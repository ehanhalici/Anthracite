(* os/instance_lock.sats over a lock of the open lock file (fcntl). It ends when the descriptor that took it is
   closed, by the process or by its end, however that comes; another descriptor of the same file, the
   process's own too, is refused the lock and changes nothing by its close. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/instance_lock.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/files_io.sats"
staload "os_posix/instance_lock_c.sats"
staload "os_posix/instance_lock_pid.sats"
#include "foundation/checked_ix.hats"

(* A system numbers its processes from 1. *)
fn own_pid():<> Nat = let
    val pid = int_word(os_getpid())
in
    if pid > 0 then pid else 0
end

(* An end that changes nothing: the lock is held whether the file names its holder or not. *)
fn named_free(r: Effected):<> void =
    case+ r of
    | ~EffectDone() => ()
    | ~EffectFailed(_) => ()

(* The line of this process, whose bytes begin at the index start of the array, into the file. *)
fn line_written{d:nat}{l:addr}{i:nat | i < PID_DIGITS}(
    held: !FdHeld(d), at: !array_v(byte, l, PID_LINE_BYTES) | fd: int(d),
    line: ptr(l),
    start: int(i)
):<!wrt> Effected = let
    prval (front, rest) = array_v_split{byte}{l}{PID_LINE_BYTES}{i}(at)
    val written =
        fd_write_array(held, rest | fd, ptr_add<byte>(line, start), PID_LINE_BYTES - start)
    prval () = at := array_v_unsplit{byte}{l}{i,PID_LINE_BYTES - i}(front, rest)
in
    written
end

(* The file names this process, and nothing of a holder before it stays. *)
fn holder_written{d:nat}(held: !FdHeld(d) | fd: int(d)):<!wrt> void =
    if int_word(os_ftruncate(held | fd, 0L)) = 0 then let
        var line = @[byte][PID_LINE_BYTES] (byte_of_int(0))
        val start = pid_line_put(view@(line) | addr@(line), own_pid())
        val () = named_free(line_written(held, view@(line) | fd, addr@(line), start))
    in
    end

(* The bytes at the start of the file its holder is looked for in. *)
#define PID_TEXT_BYTES 31

(* The process the file names, 0 for none. *)
fn holder_read{d:nat}(held: !FdHeld(d) | fd: int(d)):<!wrt> Nat = let
    var text = @[byte][PID_TEXT_BYTES] (byte_of_int(0))
    val got = fd_read_array(held, view@(text) | fd, addr@(text), PID_TEXT_BYTES)
in
    if got <= 0 then
        0
    else if got > PID_TEXT_BYTES then
        0
    else
        pid_named(view@(text) | addr@(text), got)
end

(* The whole file, however long it grows, is asked for: a length of 0 has no end. *)
fn lock_asked{d:nat}(held: !FdHeld(d) | fd: int(d)):<!wrt> [r:int] int(r) = let
    var range: LockRange
    val () = range.l_type := int_word(F_WRLCK)
    val () = range.l_whence := int_word(SEEK_SET)
    val () = range.l_start := 0L
    val () = range.l_len := 0L
    val () = range.l_pid := 0
in
    int_word(os_lock_asked(held | fd, F_OFD_SETLK, range))
end

(* Whether the lock that was just refused is held: other refusals name no holder. *)
fn is_held():<!wrt> bool = let
    val why = int_word(errno_now)
in
    if why = int_word(EAGAIN) then
        true
    else
        why = int_word(EACCES)
end

fn lock_from{d:nat}(held: FdHeld(d) | fd: int(d)):<!wrt> LockTry =
    if lock_asked(held | fd) >= 0 then let
        val () = holder_written(held | fd)
    in
        LockTaken((held | fd))
    end else if is_held() then let
        val holder = holder_read(held | fd)
        val () = fd_close(held | fd)
    in
        LockTakenBy(holder)
    end else let
        val () = fd_close(held | fd)
    in
        LockNoFile()
    end

(* rw-r--r-- *)
macdef LOCK_FILE_MODE = 0644

implement instance_lock(path) = let
    prval opened = unit_v()
    val flags = g0uint_lor(O_CREAT, g0uint_lor(O_RDWR, O_CLOEXEC))
    val fd = os_open_lock(opened | path, flags, i2u(LOCK_FILE_MODE))
in
    if fd >= 0 then let
        prval Some_v(held) = opened
    in
        lock_from(held | fd)
    end else let
        prval None_v() = opened
    in
        LockNoFile()
    end
end

(* The close gives the lock back. *)
implement instance_unlock(hold) = let
    val (held | fd) = hold
in
    fd_close(held | fd)
end
