(* A text for a call of Windows in a room of the caller's, for the faces that may not take memory: the lock of the
   instance and the opening of a link. Everything else has os_win/wide.sats. *)
staload "foundation/arith.sats"

stadef WIDE_ROOM_UNITS = 32768

macdef WIDE_ROOM_UNITS = 32768

(* The number itself stands here: patsopt gives a C array no size by a name for it. *)
typedef WideRoom = @[usint][32768]

(* Where in the room the text starts, or ~1 for one no call takes: bytes that are no UTF-8, or too many. A 0
   stands behind it. *)
typedef TextStart = [s:int | ~1 <= s; s < WIDE_ROOM_UNITS] int(s)

fun wide_text_put(room: &WideRoom, text: string):<!wrt> TextStart
(* The same of a path of the program: whole, and in the form without a limit of its length. *)
fun wide_path_put(room: &WideRoom, path: string):<!wrt> TextStart
