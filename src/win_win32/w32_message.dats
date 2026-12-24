#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win_win32/event_ring.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/w32_numbers.sats"

(* ---- Words ---- *)

(* The bits of a negative word are those of ~1 less the bits of its distance from it. *)
implement halves_of(word) =
    if word >= 0 then
        @{low = word % 65536, high = word / 65536}
    else let
        val below = ~1 - word
    in
        @{low = 65535 - below % 65536, high = 65535 - below / 65536}
    end

implement half_signed(half) = if half < 32768 then half else half - 65536

(* ---- Messages ---- *)

fn pointer_message(number: Half):<> WindowMessage =
    if number = WM_MOUSEMOVE then
        MessageMove()
    else if number = WM_LBUTTONDOWN then
        MessageLeftDown()
    else if number = WM_LBUTTONUP then
        MessageLeftUp()
    else if number = WM_RBUTTONDOWN then
        MessageRightDown()
    else if number = WM_RBUTTONUP then
        MessageRightUp()
    else if number = WM_MBUTTONDOWN then
        MessageMiddleDown()
    else if number = WM_MBUTTONUP then
        MessageMiddleUp()
    else if number = WM_MOUSEWHEEL then
        MessageWheel()
    else if number = WM_CAPTURECHANGED then
        MessageCaptureLost()
    else if number = WM_DESTROYCLIPBOARD then
        MessageClipboardLost()
    else
        MessageOther()

fn key_message(number: Half):<> WindowMessage =
    if number = WM_KEYDOWN then
        MessageKey()
    else if number = WM_SYSKEYDOWN then
        MessageAltKey()
    else if number = WM_KEYUP orelse number = WM_SYSKEYUP then
        MessageKeyUp()
    else if number = WM_CHAR then
        MessageChar()
    else
        MessageOther()

fn frame_message(number: Half):<> WindowMessage =
    if number = WM_SIZE then
        MessageSize()
    else if number = WM_PAINT then
        MessagePaint()
    else if number = WM_ERASEBKGND then
        MessageErase()
    else if number = WM_CLOSE then
        MessageClose()
    else if number = WM_QUERYENDSESSION then
        MessageAskEnd()
    else if number = WM_ENDSESSION then
        MessageEnd()
    else
        MessageOther()

implement message_of(number) =
    if number >= WM_MOUSEMOVE then
        pointer_message(number)
    else if number >= WM_KEYDOWN then
        key_message(number)
    else
        frame_message(number)

(* ---- The pointer ---- *)

fn no_mods():<> Mods = @{ctrl = false, shift = false, alt = false}

fn same_mods(a: Mods, b: Mods):<> bool =
    a.ctrl = b.ctrl andalso a.shift = b.shift andalso a.alt = b.alt

implement pointer_new() = @{x = ~32768, y = ~32768, mods = no_mods(), held = 0, wheel = 0}

implement pointer_holds(pointer) = pointer.held > 0

fn pointed(
    kind: EvKind,
    button: ButtonRead,
    x: SignedHalf,
    y: SignedHalf,
    mods: Mods
):<> WindowEvent = @{kind = kind, x = x, y = y, button = button, mods = mods, key = 0, letter = 0}

fn pointer_at(
    pointer: &PointerState >> _,
    x: SignedHalf,
    y: SignedHalf,
    mods: Mods
):<!wrt> void = let
    val () = pointer.x := x
    val () = pointer.y := y
in
    pointer.mods := mods
end

implement pointer_moved(pointer, x, y, mods) =
    if pointer.x = x andalso pointer.y = y andalso same_mods(pointer.mods, mods) then
        event_bare(KindNone())
    else let
        val () = pointer_at(pointer, x, y, mods)
    in
        pointed(KindMotion(), ReadNoButton(), x, y, mods)
    end

fn button_bit{b:int}(button: PointerButton(b)):<> [b == 1 || b == 2 || b == 4] int(b) =
    case+ button of
    | PointerLeft() => 1
    | PointerMiddle() => 2
    | PointerRight() => 4

fn button_read{b:int}(button: PointerButton(b)):<> ButtonRead =
    case+ button of
    | PointerLeft() => ReadLeft()
    | PointerMiddle() => ReadMiddle()
    | PointerRight() => ReadRight()

(* Which buttons are held, one by one. *)
typedef HeldButtons = @{
    left = natLte(1),
    middle = natLte(1),
    right = natLte(1)
}

fn held_buttons(held: natLt(8)):<> HeldButtons =
    @{left = held % 2, middle = (held / 2) % 2, right = held / 4}

fn held_sum(h: HeldButtons):<> natLt(8) = h.left + 2 * h.middle + 4 * h.right

(* The buttons held once this one is, or is not. *)
fn held_with{b:int}(held: natLt(8), button: PointerButton(b), now: natLte(1)):<> natLt(8) = let
    val h = held_buttons(held)
in
    case+ button of
    | PointerLeft() => held_sum(@{left = now, middle = h.middle, right = h.right})
    | PointerMiddle() => held_sum(@{left = h.left, middle = now, right = h.right})
    | PointerRight() => held_sum(@{left = h.left, middle = h.middle, right = now})
end

implement pointer_down(pointer, button, x, y, mods) = let
    val () = pointer_at(pointer, x, y, mods)
    val () = pointer.held := held_with(pointer.held, button, 1)
in
    pointed(KindDown(), button_read(button), x, y, mods)
end

implement pointer_up(pointer, button, x, y, mods) = let
    val () = pointer_at(pointer, x, y, mods)
    val held = held_with(pointer.held, button, 0)
in
    if held = pointer.held then
        event_bare(KindNone())
    else let
        val () = pointer.held := held
    in
        pointed(KindUp(), button_read(button), x, y, mods)
    end
end

implement pointer_let_go(pointer) = let
    val h = held_buttons(pointer.held)
in
    if h.left = 1 then
        pointer_up(pointer, PointerLeft(), pointer.x, pointer.y, pointer.mods)
    else if h.middle = 1 then
        pointer_up(pointer, PointerMiddle(), pointer.x, pointer.y, pointer.mods)
    else if h.right = 1 then
        pointer_up(pointer, PointerRight(), pointer.x, pointer.y, pointer.mods)
    else
        event_bare(KindNone())
end

(* A turn the other way begins anew. *)
fn wheel_begun(rest: WheelRest, turned: SignedHalf):<> WheelRest =
    if rest > 0 then
        (if turned < 0 then 0 else rest)
    else if rest < 0 then
        (if turned > 0 then 0 else rest)
    else
        0

implement pointer_wheel(pointer, turned) = let
    val all = wheel_begun(pointer.wheel, turned) + turned
in
    if all >= 0 then let
        val () = pointer.wheel := all % 120
    in
        all / 120
    end else let
        val () = pointer.wheel := ~((~all) % 120)
    in
        ~((~all) / 120)
    end
end

implement wheel_event(way, x, y, mods) =
    case+ way of
    | WheelAway() => pointed(KindWheel(), ReadWheelUp(), x, y, mods)
    | WheelNear() => pointed(KindWheel(), ReadWheelDown(), x, y, mods)

(* ---- The window ---- *)

implement size_event(w, h) =
    if w = 0 orelse h = 0 then
        event_bare(KindNone())
    else
        @{
            kind = KindResize(),
            x = w,
            y = h,
            button = ReadNoButton(),
            mods = no_mods(),
            key = 0,
            letter = 0
        }

(* ---- Waiting ---- *)

(* A handle that is given up by a thread that ended (WAIT_ABANDONED_0 and on) tells nothing any more. *)
implement wait_end_of(code, handles) =
    if code = WAIT_TIMEOUT then
        WaitNothing()
    else if code < WAIT_OBJECT_0 then
        WaitBroken()
    else if code > handles then
        WaitBroken()
    else if code = handles then
        WaitMessage()
    else if code = 0 then
        WaitFirst()
    else
        WaitSecond()

(* ---- Characters ---- *)

implement is_first_half(unit) = 0xD800 <= unit andalso unit < 0xDC00
