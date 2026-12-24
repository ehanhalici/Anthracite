(* The window function, and what the opening of the window shares with it. *)
staload "foundation/pixel.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/win_state.sats"
staload "win_win32/window_c.sats"

(* The lower 32 bits of the eight bytes a message brings, in two halves: what is read of them is there. *)
fun halves_in(bytes: ullint):<!wrt> Halves

(* The name the cell is tied to the window under. *)
stadef CELL_NAME_UNITS = 2

macdef CELL_NAME_UNITS = 2

fun cell_named(name: &(@[usint][CELL_NAME_UNITS]) >> _):<!wrt> void

(* The window around a client area of w x h, on a screen of dpi dots an inch. *)
fun window_around(w: PxPos, h: PxPos, dpi: uint):<!ref,!wrt> @(PxSum, PxSum)

(* Windows calls this with every message of the window. It turns a message into an event of the ring, and leaves to
   Windows what it does not know. *)
fun window_function{m:nat}{p:addr}(
    held: !MessageHolds(m, p) | window: ptr,
    message: uint(m),
    w: ullint,
    p: ptr(p)
):<fun1> llint
