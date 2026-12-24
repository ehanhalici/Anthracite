%{#
#include <windows.h>
%}

(* The conversions of Windows itself, for the calls that may not take memory: wide_room.dats alone imports this
   face. *)
staload "foundation/arith.sats"
staload "os_win/wide_room.sats"

macdef CP_UTF8 = $extval(uint, "CP_UTF8")
(* Bytes that are no UTF-8 are a failure. *)
macdef MB_ERR_INVALID_CHARS = $extval(uint, "MB_ERR_INVALID_CHARS")

(* The C string text (count ~1) as units into room, its 0 with them: how many there are, 0 when it failed. *)
fun os_text_to_units(
    page: uint,
    flags: uint,
    text: string,
    count: int(~1),
    units: &WideRoom >> _,
    room: int(WIDE_ROOM_UNITS)
):<!wrt> int = "mac#MultiByteToWideChar"

(* The whole path into the count units at full, which stand in the room at l from the unit o on; name is
   the_null_ptr. How many there are without the 0 behind them, or with it when there is too little room; 0 when it
   failed. *)
fun os_full_path{l:addr}{o,n:nat | o + n <= WIDE_ROOM_UNITS}(
    room: !WideRoom @ l | path: &WideRoom,
    count: uint(n),
    full: ptr(l + o * sizeof(usint)),
    name: ptr
):<!wrt> uint = "mac#GetFullPathNameW"
