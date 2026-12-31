(* What Java tells the program: messages of four numbers, 32 bits each in the order of the machine (android/java, Link).
   Pure: any four numbers are read to one of these. *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "win/event_ring.sats"

stadef MESSAGE_BYTES = 16

macdef MESSAGE_BYTES = 16

(* The first number says of what the message is, the next two are a size or a place in pixels of the surface. *)
macdef TOLD_SURFACE = 1
macdef TOLD_SURFACE_GONE = 2
macdef TOLD_MOVE = 3
macdef TOLD_DOWN = 4
macdef TOLD_UP = 5
macdef TOLD_WHEEL_UP = 6
macdef TOLD_WHEEL_DOWN = 7
macdef TOLD_CLOSE = 8

datavtype Told =
    (* a window of this size waits in the other socket: from now on the frames go there *)
    | ToldSurface of (PxPos, PxPos)
    (* the window is taken away; Java waits for the answer (link_let_go) *)
    | ToldSurfaceGone of ()
    | ToldEvent of WindowEvent
    (* no message there is *)
    | ToldNonsense of ()

fun told_of(message: !BufN(MESSAGE_BYTES)):<1> Told
