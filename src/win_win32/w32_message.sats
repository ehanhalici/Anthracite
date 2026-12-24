(* What the messages of Windows mean, from the numbers in them: pure, so every case can be asked without a window, on every
   system. *)
staload "foundation/arith.sats"
staload "win/input.sats"
staload "win_win32/event_ring.sats"

(* ---- Words ---- *)

(* The two halves of 32 bits, each a number without a sign or with one. *)
typedef Half = natLt(65536)
typedef SignedHalf = [v:int | ~32768 <= v; v < 32768] int(v)

typedef Halves = @{
    low = Half,
    high = Half
}

fun halves_of{v:int | I32_MIN <= v; v <= I32_MAX}(word: int(v)):<> Halves
fun half_signed(half: Half):<> SignedHalf

(* ---- Messages ---- *)

(* The messages the window acts on. *)
datatype WindowMessage =
    | MessageSize
    | MessagePaint
    | MessageErase
    | MessageClose
    (* the session is to end, and it does *)
    | MessageAskEnd
    | MessageEnd
    (* a key goes down, with Alt or without; what a key that is let go says is nothing *)
    | MessageKey
    | MessageAltKey
    | MessageKeyUp
    (* a character no key of this window was found with: of an input method, or typed by its number *)
    | MessageChar
    | MessageMove
    | MessageLeftDown
    | MessageLeftUp
    | MessageMiddleDown
    | MessageMiddleUp
    | MessageRightDown
    | MessageRightUp
    | MessageWheel
    | MessageCaptureLost
    | MessageClipboardLost
    (* Windows itself knows what to do *)
    | MessageOther

fun message_of(number: Half):<> WindowMessage

(* ---- The pointer ---- *)

(* A button of the pointer, by its bit among those held. *)
datatype PointerButton(int) =
    | PointerLeft(1)
    | PointerMiddle(2)
    | PointerRight(4)

(* What is left of a turn of the wheel that is no whole step yet. *)
typedef WheelRest = [r:int | ~120 < r; r < 120] int(r)

(* The pointer as the program was told of it last: where it is in the window, which buttons are held (the sum of their
   bits), and what the wheel has turned since its last step. *)
typedef PointerState = @{
    x = SignedHalf,
    y = SignedHalf,
    mods = Mods,
    held = natLt(8),
    wheel = WheelRest
}

fun pointer_new():<> PointerState
fun pointer_holds(pointer: &PointerState):<> bool

(* The pointer is at a point; KindNone when it is there already: Windows says so again when a window moves under it. *)
fun pointer_moved(
    pointer: &PointerState >> _,
    x: SignedHalf,
    y: SignedHalf,
    mods: Mods
):<!wrt> WindowEvent
fun pointer_down{b:int}(
    pointer: &PointerState >> _,
    button: PointerButton(b),
    x: SignedHalf,
    y: SignedHalf,
    mods: Mods
):<!wrt> WindowEvent
(* KindNone for a button that is not held: it went down in another window. *)
fun pointer_up{b:int}(
    pointer: &PointerState >> _,
    button: PointerButton(b),
    x: SignedHalf,
    y: SignedHalf,
    mods: Mods
):<!wrt> WindowEvent
(* Lets go of one button that is held, where the pointer was last; KindNone when none is. *)
fun pointer_let_go(pointer: &PointerState >> _):<!wrt> WindowEvent

(* The wheel turned: the steps there are now, above 0 away from the user. A step is 120; a finer wheel sends parts of one,
   which add up until it turns the other way. *)
typedef WheelSteps = [s:int | ~274 <= s; s <= 274] int(s)

fun pointer_wheel(pointer: &PointerState >> _, turned: SignedHalf):<!wrt> WheelSteps

(* Which way one step goes. *)
datatype WheelWay =
    | WheelAway
    | WheelNear

fun wheel_event(way: WheelWay, x: SignedHalf, y: SignedHalf, mods: Mods):<> WindowEvent

(* ---- The window ---- *)

(* The client area is w by h now; KindNone for one that shows nothing. *)
fun size_event(w: Half, h: Half):<> WindowEvent

(* ---- Waiting ---- *)

(* What a wait for a number of handles and the messages answered. *)
datatype WaitEnd =
    (* the handle of that number, the first or the second *)
    | WaitFirst
    | WaitSecond
    | WaitMessage
    | WaitNothing
    | WaitBroken

fun wait_end_of{v:int}(code: int(v), handles: natLte(2)):<> WaitEnd

(* ---- Characters ---- *)

(* The units that are taken of what one key types, and the bytes they stand in. A character of UTF-16 is at most three
   bytes of UTF-8 a unit, so what these units say fits KEY_TEXT_BYTES. *)
stadef TYPED_UNITS = 20
stadef TYPED_BYTES = 40

macdef TYPED_UNITS = 20
macdef TYPED_BYTES = 40

(* The unit is the first half of a character that is two of them. *)
fun is_first_half(unit: Half):<> bool
