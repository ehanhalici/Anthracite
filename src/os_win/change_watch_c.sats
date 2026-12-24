%{#
#include <windows.h>
%}

(* The calls behind the watcher, as they answer: change_watch_win.dats alone imports this face. *)
staload "foundation/arith.sats"
staload "os_win/handle.sats"
staload "os_win/watch_state.sats"

(* An event of the watcher: attributes and name are the_null_ptr; with by_hand 1 it stays set until it is reset. *)
fun os_event_new(
    attributes: ptr,
    by_hand: int,
    is_set: int,
    name: ptr
):<!wrt> [e:agez] (option_v(Held(e), e > null) | ptr(e)) = "mac#CreateEventW"
fun os_event_reset(event: ptr):<!wrt> int = "mac#ResetEvent"

macdef WAIT_OBJECT_0 = $extval(uint, "WAIT_OBJECT_0")

(* With milliseconds 0 it does not wait, and tells whether the event is set. *)
fun os_wait_one(event: ptr, milliseconds: uint):<!wrt> uint = "mac#WaitForSingleObject"

macdef FILE_LIST_DIRECTORY = $extval(uint, "FILE_LIST_DIRECTORY")
macdef FILE_READ_ATTRIBUTES = $extval(uint, "FILE_READ_ATTRIBUTES")
macdef OPEN_EXISTING = $extval(uint, "OPEN_EXISTING")
macdef FILE_FLAG_BACKUP_SEMANTICS = $extval(uint, "FILE_FLAG_BACKUP_SEMANTICS")
macdef FILE_FLAG_OVERLAPPED = $extval(uint, "FILE_FLAG_OVERLAPPED")

(* ---- The room of a read ---- *)

(* The most one call can be asked for when the directory is on another machine. *)
stadef WATCH_BYTES = 65536

macdef WATCH_BYTES = 65536

(* OVERLAPPED (minwinbase.h), the words by which the system knows a read that goes on, and behind them the room of the
   records. *)
stadef READ_WORDS_BYTES = 32

macdef READ_WORDS_BYTES = 32

typedef ReadWords = $extype_struct "struct _OVERLAPPED" of {
    Internal = ullint,
    InternalHigh = ullint,
    Offset = uint,
    OffsetHigh = uint,
    hEvent = ptr
}

viewdef ReadRoom(l:addr) =
    (ReadWords @ l, array_v(byte, l + READ_WORDS_BYTES * sizeof(byte), WATCH_BYTES))

(* Memory that stays where it is, all zeros. *)
macdef LPTR = $extval(uint, "LPTR")

fun os_read_room_new(
    flags: uint,
    size: size_t(READ_WORDS_BYTES + WATCH_BYTES)
):<!wrt> [l:agez] (option_v(ReadRoom(l), l > null) | ptr(l)) = "mac#LocalAlloc"
(* the_null_ptr when it is done. *)
fun os_read_room_free{l:agz}(room: ReadRoom(l) | at: ptr(l)):<!wrt> ptr = "mac#LocalFree"

(* ---- Reads ---- *)

(* The changes that are asked for: a name that comes, goes or changes, of a file or a directory, and a write. *)
macdef FILE_NOTIFY_CHANGE_FILE_NAME = $extval(uint, "FILE_NOTIFY_CHANGE_FILE_NAME")
macdef FILE_NOTIFY_CHANGE_DIR_NAME = $extval(uint, "FILE_NOTIFY_CHANGE_DIR_NAME")
macdef FILE_NOTIFY_CHANGE_LAST_WRITE = $extval(uint, "FILE_NOTIFY_CHANGE_LAST_WRITE")

(* What a read that was asked for leaves: it goes on, or, when it could not begin (0), both rights are the caller's
   still. *)
dataview ReadAsked(addr,addr,int) =
    | {h,l:addr}{r:int | r != 0} ReadGoes(h, l, r) of ReadGoing(h, l)
    | {h,l:addr} ReadNot(h, l, 0) of (Held(h), ReadRoom(l))

(* Asks for the next changes below the directory. records is the room behind the words at l; below is 1 for the whole
   tree; written and routine are the_null_ptr. The system keeps the changes that come between two reads of one handle.
   Both rights are brought as those of a read that did not begin. *)
fun os_read_changes{h:addr}{l:agz}(
    asked: !ReadAsked(h, l, 0) >> ReadAsked(h, l, r) | directory: ptr(h),
    records: ptr(l + READ_WORDS_BYTES * sizeof(byte)),
    size: uint(WATCH_BYTES),
    below: int,
    kinds: uint,
    written: ptr,
    words: ptr(l),
    routine: ptr
):<!wrt> #[r:int] int(r) = "mac#ReadDirectoryChangesW"
(* Asks the system to end the read; it still goes on until os_read_ended is back. *)
fun os_read_cancel{h:addr}{l:agz}(
    going: !ReadGoing(h, l) | directory: ptr(h),
    words: ptr(l)
):<!wrt> int = "mac#CancelIoEx"
(* Waits (wait 1) for the end of the read, after which the room is the program's again. 0 when the read failed; else bytes
   is how many were written, 0 when there were more changes than the system could keep. *)
fun os_read_ended{h:addr}{l:agz}(
    going: ReadGoing(h, l) | directory: ptr(h),
    words: ptr(l),
    bytes: &uint >> _,
    wait: int(1)
):<!wrt>(Held(h), ReadRoom(l) | int) = "mac#GetOverlappedResult"
