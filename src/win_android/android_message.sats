(* What Java tells the program: messages of four numbers, 32 bits each in the order of the machine (android/java, Link).
   Pure: any four numbers are read to one of these. *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "win/event_ring.sats"
staload "win/system_news.sats"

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
macdef TOLD_REST = 9
macdef TOLD_FRONT = 10
(* its fourth number is the length of a text that comes on a socket of its own (os_android/java_side.sats) *)
macdef TOLD_FOLDER = 11

datavtype Told =
    (* a window of this size waits in the other socket: from now on the frames go there *)
    | ToldSurface of (PxPos, PxPos)
    (* the window is taken away; Java waits for the answer (link_let_go) *)
    | ToldSurfaceGone of ()
    | ToldEvent of WindowEvent
    (* no message there is *)
    | ToldNonsense of ()

fun told_of(message: !BufN(MESSAGE_BYTES)):<1> Told

(* ---- News of the system ----

   They wait among the events of the window, in their order: one is an event of the kind KindSystem whose x is the first
   number of its message, and whose y is the length of its text. *)

(* How long the text of an event is, which has to be taken from its socket with it: 0 when it has none. *)
fun event_text_bytes(event: WindowEvent):<> [n:nat | n <= PX_MAX] int(n)
(* What such an event tells, with the text that was brought for it. *)
fun news_of(event: WindowEvent, text: Option_vt(Buf)):<1> SystemNews
