(* Calls of Windows that the test of the window makes for itself; never linked into the app. *)

%{#
#include <windows.h>
%}

macdef GR_GDIOBJECTS = $extval(uint, "GR_GDIOBJECTS")
macdef GR_USEROBJECTS = $extval(uint, "GR_USEROBJECTS")

fun GetCurrentProcess(): ptr = "mac#GetCurrentProcess"
fun GetGuiResources(process: ptr, which: uint): uint = "mac#GetGuiResources"
fun CreateCompatibleDC(like: ptr): ptr = "mac#CreateCompatibleDC"
fun DeleteDC(context: ptr): int = "mac#DeleteDC"
fun CreateEventW(security: ptr, manual: int, set: int, name: ptr): ptr = "mac#CreateEventW"
fun SetEvent(event: ptr): int = "mac#SetEvent"
fun ResetEvent(event: ptr): int = "mac#ResetEvent"
fun CloseHandle(event: ptr): int = "mac#CloseHandle"
fun PostMessageW(window: ptr, message: uint, w: ullint, l: llint): int = "mac#PostMessageW"
fun SendMessageW(window: ptr, message: uint, w: ullint, l: llint): llint = "mac#SendMessageW"
(* The same with the address of a structure as its l. *)
fun SendMessageOf(window: ptr, message: uint, w: ullint, l: ullint): llint = "mac#SendMessageW"

macdef PLACE_KEPT = $extval(uint, "SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE")

fun SetWindowPos(
    window: ptr,
    after: ptr,
    x: int,
    y: int,
    w: int,
    h: int,
    how: uint
): int = "mac#SetWindowPos"
(* Milliseconds since Windows started. *)
fun tick_count(): uint = "mac#GetTickCount"
