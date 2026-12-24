%{#
#include <windows.h>
%}

(* The lock of a part of an open file, as Windows answers: instance_lock_win.dats alone imports this face. *)
staload "foundation/arith.sats"
staload "os_win/handle.sats"
staload "os_win/wide_room.sats"

fun os_last_error():<!wrt> uint = "mac#GetLastError"

(* The lock is held already: a file system may answer with either. *)
macdef ERROR_LOCK_VIOLATION = $extval(uint, "ERROR_LOCK_VIOLATION")
macdef ERROR_IO_PENDING = $extval(uint, "ERROR_IO_PENDING")

stacst invalid_handle:addr

macdef INVALID_HANDLE_VALUE = $extval(ptr(invalid_handle), "INVALID_HANDLE_VALUE")
macdef GENERIC_READ = $extval(uint, "GENERIC_READ")
macdef GENERIC_WRITE = $extval(uint, "GENERIC_WRITE")
macdef FILE_SHARE_READ = $extval(uint, "FILE_SHARE_READ")
macdef FILE_SHARE_WRITE = $extval(uint, "FILE_SHARE_WRITE")
macdef OPEN_ALWAYS = $extval(uint, "OPEN_ALWAYS")
macdef FILE_ATTRIBUTE_NORMAL = $extval(uint, "FILE_ATTRIBUTE_NORMAL")

(* The file whose path stands in the room at l from the unit o on. security and template are the_null_ptr. *)
fun os_create_file{l:addr}{o:nat | o < WIDE_ROOM_UNITS}(
    room: !WideRoom @ l | path: ptr(l + o * sizeof(usint)),
    access: uint,
    share: uint,
    security: ptr,
    how: uint,
    flags: uint,
    template: ptr
):<!wrt> [h:addr] (option_v(Held(h), h != invalid_handle) | ptr(h)) = "mac#CreateFileW"

macdef LOCKFILE_EXCLUSIVE_LOCK = $extval(uint, "LOCKFILE_EXCLUSIVE_LOCK")
macdef LOCKFILE_FAIL_IMMEDIATELY = $extval(uint, "LOCKFILE_FAIL_IMMEDIATELY")

(* Where the locked bytes start. *)
typedef LockStart = $extype_struct "struct _OVERLAPPED" of {
    Internal = ullint,
    InternalHigh = ullint,
    Offset = uint,
    OffsetHigh = uint,
    hEvent = ptr
}

(* The lock of low + 2^32 * high bytes; 0 when it is not given. It is the open file's, and ends with it. *)
fun os_lock_file{h:addr}(
    held: !Held(h) | handle: ptr(h),
    flags: uint,
    reserved: uint,
    low: uint,
    high: uint,
    start: &LockStart
):<!wrt> int = "mac#LockFileEx"
(* The file ends where it is read and written next. *)
fun os_set_end{h:addr}(held: !Held(h) | handle: ptr(h)):<!wrt> int = "mac#SetEndOfFile"
fun os_process_number():<> uint = "mac#GetCurrentProcessId"
