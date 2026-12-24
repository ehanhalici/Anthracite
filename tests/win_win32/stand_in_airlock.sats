(* The calls the stand-in of the operating system makes (tests/win_win32/stand_in_os.dats); never linked into the app. *)
staload "os/log_out.sats"
staload "os/threads.sats"

%{#
#include <windows.h>
#include <stdio.h>
%}

macdef MEM_RESERVE = $extval(uint, "MEM_RESERVE")
macdef MEM_COMMIT = $extval(uint, "MEM_COMMIT")
macdef MEM_RELEASE = $extval(uint, "MEM_RELEASE")
macdef PAGE_NOACCESS = $extval(uint, "PAGE_NOACCESS")
macdef PAGE_READWRITE = $extval(uint, "PAGE_READWRITE")

fun VirtualAlloc(at: ptr, bytes: ullint, how: uint, access: uint):<!wrt> ptr = "mac#VirtualAlloc"
fun VirtualFree(at: ptr, bytes: ullint, how: uint):<!wrt> int = "mac#VirtualFree"
fun CreateThread(
    security: ptr,
    stack: ullint,
    body: ThreadBody,
    word: ptr,
    how: uint,
    number: ptr
):<!wrt> ptr = "mac#CreateThread"
fun SwitchToThread():<!wrt> int = "mac#SwitchToThread"
fun Sleep(milliseconds: uint):<!wrt> void = "mac#Sleep"

typedef TickCount = [v:nat | v <= 1000000000000] llint(v)

(* Milliseconds since Windows started. *)
fun ticks():<!ref> TickCount = "mac#GetTickCount64"

fun stream_taken(stream: FILEref):<!wrt>(LogHeld | void) = "mac#_lock_file"
fun stream_given(held: LogHeld | stream: FILEref):<!wrt> void = "mac#_unlock_file"
fun stream_write{l:addr}{n,o,k:nat | o + k <= n}(
    held: !LogHeld, bytes: !array_v(char, l, n) | start: ptr(l + o * sizeof(char)),
    one: size_t(1),
    count: size_t(k),
    stream: FILEref
):<!wrt> [r:nat | r <= k] size_t(r) = "mac#fwrite"
