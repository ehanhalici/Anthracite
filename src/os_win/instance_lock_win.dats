(* os/instance_lock.sats over a lock of the open lock file (LockFileEx). It ends when the handle that took it is
   closed, by the process or by its end, however that comes; another handle of the same file, the process's own too, is
   refused the lock and changes nothing by its close.
   A locked byte can be read by nobody else, and the file names its holder: the byte that is locked lies far behind
   the last one the file has. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/instance_lock.sats"
staload "os_win/handle.sats"
staload "os_win/files_io.sats"
staload "os_win/instance_lock_c.sats"
staload "os_win/lock_holder.sats"
staload "os_win/wide_room.sats"
#include "foundation/checked_ix.hats"

fn own_number():<> Nat = let
    val number = int_word(g0uint2int_uint_int(os_process_number()))
in
    if number > 0 then number else 0
end

(* An end that changes nothing: the lock is held whether the file names its holder or not. *)
fn named_free(r: Effected):<> void =
    case+ r of
    | ~EffectDone() => ()
    | ~EffectFailed(_) => ()

(* The line of this process, whose bytes begin at the index start of the array, into the file. *)
fn line_written{h:addr}{l:addr}{i:nat | i < PID_DIGITS}(
    held: !Held(h), at: !array_v(byte, l, PID_LINE_BYTES) | handle: ptr(h),
    line: ptr(l),
    start: int(i)
):<!wrt> Effected = let
    prval (front, rest) = array_v_split{byte}{l}{PID_LINE_BYTES}{i}(at)
    val written =
        handle_write_array(held, rest | handle, ptr_add<byte>(line, start), PID_LINE_BYTES - start)
    prval () = at := array_v_unsplit{byte}{l}{i,PID_LINE_BYTES - i}(front, rest)
in
    written
end

(* The file names this process, and nothing of a holder before it stays: nothing was read or written through this
   handle yet, so the file ends at its start. *)
fn holder_written{h:addr}(held: !Held(h) | handle: ptr(h)):<!wrt> void =
    if int_word(os_set_end(held | handle)) <> 0 then let
        var line = @[byte][PID_LINE_BYTES] (byte_of_int(0))
        val start = pid_line_put(view@(line) | addr@(line), own_number())
        val () = named_free(line_written(held, view@(line) | handle, addr@(line), start))
    in
    end

(* The bytes at the start of the file its holder is looked for in. *)
#define PID_TEXT_BYTES 31

(* The process the file names, 0 for none. *)
fn holder_read{h:addr}(held: !Held(h) | handle: ptr(h)):<!wrt> Nat = let
    var text = @[byte][PID_TEXT_BYTES] (byte_of_int(0))
    val got = handle_read_array(held, view@(text) | handle, addr@(text), PID_TEXT_BYTES)
in
    if got <= 0 then
        0
    else
        pid_named(view@(text) | addr@(text), got)
end

(* 2^62. *)
macdef LOCK_OFFSET_HIGH = 0x40000000u

datatype LockAsked =
    | LockGiven
    | LockHeld
    | LockRefused

(* Whether the lock that was just refused is held: other refusals name no holder. *)
fn refusal():<!wrt> LockAsked = let
    val why = os_last_error()
in
    if why = ERROR_LOCK_VIOLATION then
        LockHeld()
    else if why = ERROR_IO_PENDING then
        LockHeld()
    else
        LockRefused()
end

fn lock_asked{h:addr}(held: !Held(h) | handle: ptr(h)):<!wrt> LockAsked = let
    var start: LockStart
    val () = start.Internal := 0ULL
    val () = start.InternalHigh := 0ULL
    val () = start.Offset := 0u
    val () = start.OffsetHigh := LOCK_OFFSET_HIGH
    val () = start.hEvent := the_null_ptr
    val flags = g0uint_lor(LOCKFILE_EXCLUSIVE_LOCK, LOCKFILE_FAIL_IMMEDIATELY)
in
    if int_word(os_lock_file(held | handle, flags, 0u, 1u, 0u, start)) <> 0 then
        LockGiven()
    else
        refusal()
end

fn lock_from{h:agz}(held: Held(h) | handle: ptr(h)):<!wrt> LockTry =
    case+ lock_asked(held | handle) of
    | LockGiven() => let
            val () = holder_written(held | handle)
        in
            LockTaken((held | handle))
        end
    | LockHeld() => let
            val holder = holder_read(held | handle)
            val () = handle_close(held | handle)
        in
            LockTakenBy(holder)
        end
    | LockRefused() => let
            val () = handle_close(held | handle)
        in
            LockNoFile()
        end

(* The file is not removed or renamed while somebody has it open: another program's lock would then be of another file. *)
fn lock_at{s:nat | s < WIDE_ROOM_UNITS}(room: &WideRoom, start: int(s)):<!wrt> LockTry = let
    val (opened | handle) = os_create_file{..}{s}(
        view@ room | ptr_add<usint>(addr@ room, start),
        g0uint_lor(GENERIC_READ, GENERIC_WRITE),
        g0uint_lor(FILE_SHARE_READ, FILE_SHARE_WRITE),
        the_null_ptr,
        OPEN_ALWAYS,
        FILE_ATTRIBUTE_NORMAL,
        the_null_ptr
    )
in
    if handle = INVALID_HANDLE_VALUE then let
        prval None_v() = opened
    in
        LockNoFile()
    end else let
        prval Some_v(held) = opened
    in
        if handle > the_null_ptr then
            lock_from(held | handle)
        else let
            (* never: a file that is open has a handle *)
            val () = handle_close(held | handle)
        in
            LockNoFile()
        end
    end
end

implement instance_lock(path) = let
    var room: WideRoom?
    val () = array_initize_elt<usint>(room, i2sz(WIDE_ROOM_UNITS), g0int2uint_int_usint(0))
    val start = wide_path_put(room, path)
in
    if start < 0 then
        LockNoFile()
    else
        lock_at(room, start)
end

(* The close gives the lock back. *)
implement instance_unlock(hold) = let
    val (held | handle) = hold
in
    handle_close(held | handle)
end
