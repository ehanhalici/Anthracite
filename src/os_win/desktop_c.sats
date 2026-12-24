%{#
#include <windows.h>
#include <shellapi.h>
%}

(* The one call that starts a program: desktop_win.dats alone imports this face. *)
staload "os_win/wide_room.sats"

macdef SW_SHOWNORMAL = $extval(int, "SW_SHOWNORMAL")

(* Opens what the text in the room at l from the unit o on names with the program the user chose for it. That may be any
   program there is: only a link that desktop_link.sats knows may come here. window, verb, words and folder are
   the_null_ptr. What it answers is no handle: 32 or less when nothing was started. *)
fun os_shell_open{l:addr}{o:nat | o < WIDE_ROOM_UNITS}(
    room: !WideRoom @ l | window: ptr,
    verb: ptr,
    link: ptr(l + o * sizeof(usint)),
    words: ptr,
    folder: ptr,
    show: int
):<!wrt> ptr = "mac#ShellExecuteW"
