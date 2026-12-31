(* What Java tells the program: messages of four numbers, 32 bits each in the order of the machine (android/java, Link).
   Pure: any four numbers are read to one of these. *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "win/input.sats"
staload "win/event_ring.sats"
staload "win/system_news.sats"
staload "win/touch.sats"

stadef MESSAGE_BYTES = 16

macdef MESSAGE_BYTES = 16

(* The first number says of what the message is, the next two are a size or a place. A place is in
   pixels of the program (foundation/screen_fit.sats). *)
(* its size is in pixels of the screen, and its fourth number the density *)
macdef TOLD_SURFACE = 1
macdef TOLD_SURFACE_GONE = 2
(* a mouse; the fingers have messages of their own *)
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
(* its fourth number is the length of what is typed (EDIT_HEAD_BYTES and a text) *)
macdef TOLD_EDIT = 12
(* a key: its number among Android's and the held ones (KEY_SHIFTED ..), and the character it types *)
macdef TOLD_KEY = 13
(* the text of the clipboard, as was asked, which can be none *)
macdef TOLD_PASTE = 14
(* the fingers: the fourth number is the time in milliseconds *)
macdef TOLD_TOUCH_DOWN = 15
macdef TOLD_TOUCH_MOVE = 16
macdef TOLD_TOUCH_UP = 17
(* the second number is how far two are apart *)
macdef TOLD_TOUCH_TWO = 18
macdef TOLD_TOUCH_LOST = 19
(* how far a finger may go that has not moved, in pixels, and how long one lies that holds, in milliseconds *)
macdef TOLD_TOUCH_RULES = 20

(* the user goes one step back *)
stadef TOLD_BACK = 21

macdef TOLD_BACK = 21

(* What of the second number of a key is held with it, on top of the key's own number. *)
macdef KEY_SHIFTED = 65536
macdef KEY_WITH_CTRL = 131072
macdef KEY_WITH_ALT = 262144

(* A character of Unicode, 0 for none. *)
typedef Typed = [c:nat | c < 1114112] int(c)

datavtype Told =
    (* a window on this screen waits in the other socket: from now on the frames go there *)
    | ToldSurface of ScreenFit
    (* the window is taken away; Java waits for the answer (link_let_go) *)
    | ToldSurfaceGone of ()
    | ToldEvent of WindowEvent
    (* a key that types the character, 0 when it types none *)
    | ToldKey of (WindowEvent, Typed)
    | ToldTouch of Touch
    | ToldRules of TouchRules
    (* no message there is *)
    | ToldNonsense of ()

fun told_of(message: !BufN(MESSAGE_BYTES)):<1> Told

(* The character as UTF-8 at the start of text: how many bytes that are. *)
fun typed_text(text: !BufN(KEY_TEXT_BYTES), c: Typed):<!wrt> TypedCount

(* ---- News of the system ----

   They wait among the events of the window, in their order: one is an event of the kind KindSystem whose x is the first
   number of its message, and whose y is the length of its text. A paste is an event of the kind KindSelNotify, as on the
   desktops, with the length of its text in y as well.

   The text of an edit begins with five numbers, as a message has them: the parts of a FieldEdit in their order
   (win/text_field.sats). *)
stadef EDIT_HEAD_BYTES = 20

macdef EDIT_HEAD_BYTES = 20

(* What of the window's events comes of a gesture is one of the kind KindSystem at its place, whose letter tells which; a
   short touch has none. *)
fun gesture_event(gesture: Gesture):<> WindowEvent

(* How long the text of an event is, which has to be taken from its socket with it: 0 when it has none. *)
fun event_text_bytes(event: WindowEvent):<> [n:nat | n <= PX_MAX] int(n)
(* What such an event tells, with the text that was brought for it. *)
fun news_of(event: WindowEvent, text: Option_vt(Buf)):<1> SystemNews
