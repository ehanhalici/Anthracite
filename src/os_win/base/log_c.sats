%{#
#include <windows.h>
%}

(* The error stream as Windows has it, and the lock its lines are written under: log_win.dats alone imports this
   face. *)
staload "os/log_out.sats"

(* The lock at the address, which starts as zeros. *)
fun os_log_lock(lock: ptr):<!wrt>(LogHeld | void) = "mac#AcquireSRWLockExclusive"
fun os_log_unlock(held: LogHeld | lock: ptr):<!wrt> void = "mac#ReleaseSRWLockExclusive"

macdef STD_ERROR_HANDLE = $extval(uint, "STD_ERROR_HANDLE")
macdef INVALID_HANDLE_VALUE = $extval(ptr, "INVALID_HANDLE_VALUE")

(* The stream of the process, which nobody closes: null when it has none, as a program with a window that was started
   from none has, and INVALID_HANDLE_VALUE when it cannot be told. *)
fun os_stream(which: uint):<!wrt> ptr = "mac#GetStdHandle"

macdef FILE_TYPE_CHAR = $extval(uint, "FILE_TYPE_CHAR")
macdef ENABLE_VIRTUAL_TERMINAL_PROCESSING = $extval(uint, "ENABLE_VIRTUAL_TERMINAL_PROCESSING")

fun os_file_type(file: ptr):<!wrt> uint = "mac#GetFileType"
(* Each int is 0 when the call failed. *)
fun os_console_mode(
    console: ptr,
    mode: &uint? >> opt(uint, r != 0)
):<!wrt> #[r:int] int(r) = "mac#GetConsoleMode"
fun os_console_mode_set(console: ptr, mode: uint):<!wrt> int = "mac#SetConsoleMode"
(* start is in the n bytes at l, and so is all it writes. overlapped is the_null_ptr. *)
fun os_write_log{l:addr}{n,o,k:nat | o + k <= n}(
    bytes: !array_v(char, l, n) | file: ptr,
    start: ptr(l + o * sizeof(char)),
    count: uint(k),
    moved: &uint? >> opt(uint, r != 0),
    overlapped: ptr
):<!wrt> #[r:int] int(r) = "mac#WriteFile"
