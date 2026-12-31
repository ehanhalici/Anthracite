(* Input values: what a window event means once src/ingress has decoded it.

   Pure types, no C: the core and the UI read key, pointer and modifier fields
   from these records and never see the raw event (src/win/win_events.sats).
   ingress_next_event (src/ingress/ingress.sats) builds them, once, in one place. *)
staload "foundation/pixel.sats"

(* The kind of an event, for the repaint decision of the loop. *)
datatype EvKind =
    | KindNone
    | KindClose
    | KindResize
    | KindExpose
    | KindKey
    | KindDown
    | KindUp
    | KindMotion
    | KindWheel
    | KindSelReq
    | KindSelNotify
    | KindSelClear
    (* news of the system itself (win/system_news.sats) *)
    | KindSystem

fun is_kind_ev(a: EvKind, b: EvKind):<> bool

(* The held modifier keys of a key, button or motion event. *)
typedef Mods = @{
    ctrl = bool,
    shift = bool,
    alt = bool
}

(* A key: printable ASCII (letters lower-case), a KEYCODE_* value up to F12 (283),
   or 0 for a key the keymap has no name for. *)
typedef KeyId = [k:nat | k <= 283] int(k)
(* The pressed letter or digit as lower-case ASCII ('a'..'z', '0'..'9'). *)
typedef KeyChar = [c:nat | c <= 122] int(c)

(* Room for the bytes one key press types. *)
#define KEY_TEXT_BYTES 64

(* One key press: its key, its letter or digit when it has one, the held modifiers.
   Linear (boxed): it is freed exactly once, by key_press_free or with its event. *)
datavtype KeyPress =
    KeyPressOf of (KeyId, Option_vt(KeyChar), Mods)

fun key_press_free(k: KeyPress):<> void
fun key_press_key(k: !KeyPress):<> KeyId
fun key_press_mods(k: !KeyPress):<> Mods
fun key_press_ctrl(k: !KeyPress):<> bool
fun key_press_shift(k: !KeyPress):<> bool
(* The pressed letter or digit, 0 when the key is neither. *)
fun key_press_char(k: !KeyPress):<> [r:nat | r <= 122] int(r)

(* The named editing keys. *)
datatype Key =
    | KeyLeft
    | KeyRight
    | KeyUp
    | KeyDown
    | KeyBackspace
    | KeyDelete
    | KeyHome
    | KeyEnd
    | KeyReturn
    | KeyTab
    | KeyEscape
    | KeyPageUp
    | KeyPageDown

(* The KeyId of a named key: KEYCODE_LEFT (257) .. KEYCODE_PAGE_DOWN (269). *)
fun key_code(k: Key):<> [c:int | 257 <= c; c <= 269] int(c)
fun key_press_is(k: !KeyPress, key: Key):<> bool

(* Buttons 1-3 press and release (EvButton); 4 and 5 are the wheel (EvWheel). *)
datatype Btn =
      BtnLeft
    | BtnMiddle
    | BtnRight
    | BtnWheelUp
    | BtnWheelDown

fun is_btn(a: Btn, b: Btn):<> bool

datatype Press =
      Pressed
    | Released

(* A button or wheel event at a window point. The point is a screen coordinate (Px), negative
   left of or above the window; ingress admits it once (ingress_pointer_of). *)
typedef Pointer = @{
    btn = Btn,
    x = Px,
    y = Px,
    mods = Mods
}

(* A pointer motion to a window point. *)
typedef Spot = @{
    x = Px,
    y = Px,
    mods = Mods
}
