(* What an X11 event means, from the fields read of it: pure, so every case can be asked without a window. *)
staload "win/input.sats"
staload "win/win_events.sats"
staload "win/key_symbol.sats"

(* The events the window acts on, by the type word of an XEvent; it says which fields the event has. *)
datatype X11Event =
    | EventKeyPress
    | EventButtonPress
    | EventButtonRelease
    | EventMotion
    | EventConfigure
    | EventExpose
    | EventClient
    | EventSelectionRequest
    | EventSelectionNotify
    | EventSelectionClear
    (* a released key, a focus or property change, and what else is told of the window *)
    | EventOther

fun x11_event_of{t:int}(kind: int(t)):<> X11Event

(* An event there is nothing to do for. *)
fun x11_nothing():<> RawEvent
(* A key: the keyboard's symbol for it, the state word, and where the pointer is. *)
fun x11_key{x,y:int}(x: int(x), y: int(y), state: uint, symbol: ulint):<> RawEvent
(* A button that goes down or up. Buttons 4 and 5 are the wheel, which turns once on each press; a button
   above them is none of the program's. *)
fun x11_press{x,y:int}(x: int(x), y: int(y), state: uint, button: uint):<> RawEvent
fun x11_release{x,y:int}(x: int(x), y: int(y), state: uint, button: uint):<> RawEvent
fun x11_motion{x,y:int}(x: int(x), y: int(y), state: uint):<> RawEvent
fun x11_resize{w,h:int}(w: int(w), h: int(h)):<> RawEvent
(* Of a run of exposed parts the last counts: left is how many are still to come. *)
fun x11_expose{n:int}(left: int(n)):<> RawEvent
(* A message whose first word is the atom of WM_DELETE_WINDOW asks the window to close. *)
fun x11_client(word: ulint, delete_window: ulint):<> RawEvent
fun x11_selection_asked():<> RawEvent
fun x11_selection_told():<> RawEvent
fun x11_selection_lost():<> RawEvent

(* What X says of a key in the words of win/key_symbol.sats: the modifiers the program asks for, and the
   symbol, 0 for one beyond an int, which X gives to no key. *)
fun x11_state_of(state: uint):<> ModifierState
fun x11_symbol_of(symbol: ulint):<> KeySymbol
(* The modifiers of the unsigned word X reports the held keys in. *)
fun x11_mods_of(state: uint):<> Mods
(* The key of a symbol, and its letter or digit; 0 when it has none. *)
fun x11_key_of(symbol: ulint):<> KeyId
fun x11_letter_of(symbol: ulint):<> KeyChar

(* The bytes a key typed, n as Xlib counts them, into room for one less than KEY_TEXT_BYTES: a count
   beyond the room is that of a text that was not written, so there are none. *)
fun x11_text_count{n:int}(n: int(n)):<> [r:nat | r < KEY_TEXT_BYTES] int(r)
