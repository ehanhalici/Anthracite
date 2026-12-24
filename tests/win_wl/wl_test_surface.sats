(* Frames of one colour, for the tests of the Wayland window: the surface they need is small enough to be
   read at a glance, and it goes through the gate every surface goes through (win_wl/wl_surface.sats). *)
staload "win/win.sats"

(* Shows a frame of the size the program knows, all of it in the colour, and tells what came of it in a
   line. *)
fun test_frame(p: !Plat, colour: uint):<1> void
(* Asks which buffers of the graphics card the compositor reads (the format's fourcc), and tells it. *)
fun test_card(p: !Plat, format: uint):<1> void
(* After test_card: shows a buffer of the card, of that format, and tells what came of it. There is no card
   here: the descriptor that goes out is that of a pipe. *)
fun test_card_frame(p: !Plat, format: uint):<1> void
