(* The window function: what Windows tells the window, as events of the ring (win_win32/event_ring.sats). What a message
   means is decided in w32_message.sats and w32_keys.sats; here it is read, and Windows is asked for what the message does
   not say.

   The cell is opened only between two calls of Windows, never across one: any of them may run this function again. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "os_win/wide.sats"
staload "win_win32/event_ring.sats"
staload "win_win32/w32_keys.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/w32_numbers.sats"
staload "win_win32/w32_proc.sats"
staload "win_win32/w32_surface.sats"
staload "win_win32/win_state.sats"
staload "win_win32/window_c.sats"
#include "foundation/checked_ix.hats"
#include "win_win32/w32_status.hats"

(* ---- Words ---- *)

implement halves_in(bytes) = let
    var word: LongWord?
    val () = word.LowPart := 0u
    val () = word.QuadPart := bytes
in
    halves_of(int_word(g0uint2int_uint_int(word.LowPart)))
end

fn pointer_bytes(p: ptr):<!wrt> ullint = let
    var word: PointerWord?
    val () = word.Alignment := 0ull
    val () = word.Buffer := p
in
    word.Alignment
end

(* ---- The cell of the window ---- *)

implement cell_named(name) = let
    val () = name.[0] := g0int2uint_int_usint(65)
in
    name.[1] := g0int2uint_int_usint(0)
end

fn ring_answered(answer: RingAnswer):<1> void =
    case+ answer of
    | RingHas() => ()
    | RingFull() => println!("event=window_event status=dropped reason=ring_full")

fn event_told{l:agz}(rest: !AtRest(l) | at: ptr(l), event: WindowEvent):<1> void = let
    prval AT_REST(cell) = rest
    val answer = ring_push(at->ring, event)
    prval () = rest := AT_REST(cell)
in
    ring_answered(answer)
end

(* ---- The size of the window ---- *)

(* How far it is from one edge of a place to the other; 0 for a place no screen has. *)
fn distance{a,b:int}(a: int(a), b: int(b)):<> PxSum =
    if a < arith_neg(PX_MAX_VALUE) then
        0
    else if a > PX_MAX_VALUE then
        0
    else if b < arith_neg(PX_MAX_VALUE) then
        0
    else if b > PX_MAX_VALUE then
        0
    else
        b - a

implement window_around(w, h, dpi) = let
    var place: Rect?
    val () = place.left := 0
    val () = place.top := 0
    val () = place.right := w
    val () = place.bottom := h
in
    if int_word(AdjustWindowRectExForDpi(place, WS_OVERLAPPEDWINDOW, 0, 0u, dpi)) = 0 then
        @(w, h)
    else
        @(distance(place.left, place.right), distance(place.top, place.bottom))
end

(* The smallest client area, that of the X11 window. *)
#define MIN_W 640
#define MIN_H 400

fn limits_set(window: ptr, limits: &SizeLimits >> _):<!ref,!wrt> void = let
    val @(w, h) = window_around(MIN_W, MIN_H, GetDpiForWindow(window))
    val () = limits.ptMinTrackSize.x := w
in
    limits.ptMinTrackSize.y := h
end

(* The window is on a screen of other dots now: it takes the place Windows gives it there. The size of what is drawn stays
   as it is, in pixels. *)
fn place_taken{l:agz}(rest: !AtRest(l) | window: ptr, place: &Rect):<1> void = let
    prval some = Some_v(rest)
    val () = call_done(int_word(SetWindowPos(
        some | window,
        the_null_ptr,
        place.left,
        place.top,
        distance(place.left, place.right),
        distance(place.top, place.bottom),
        SWP_NOZORDER lor SWP_NOACTIVATE
    )))
    prval Some_v(state) = some
    prval () = rest := state
in
end

(* The last frame is shown again. What is to be painted is settled first: until then the context of the window reaches no
   further than that. *)
fn painted{l:agz}(rest: !AtRest(l) | at: ptr(l), window: ptr):<1> void = let
    var painting: Painting?
    val () = painting.hdc := the_null_ptr
    (* the surface has a context of its own *)
    val _ = BeginPaint(rest | window, painting)
    val () = call_done(int_word(EndPaint(rest, view@ painting | window, addr@ painting)))
    prval AT_REST(cell) = rest
    val () = surface_exposed(window, at->surface)
    prval () = rest := AT_REST(cell)
in
end

(* ---- Keys ---- *)

fn is_down(key: VirtualKey):<!ref> bool = int_word(g0int2int_sint_int(GetKeyState(key))) < 0

fn held_keys():<!ref> HeldKeys =
    @{
        shift = is_down(VK_SHIFT),
        left_control = is_down(VK_LCONTROL),
        right_control = is_down(VK_RCONTROL),
        left_alt = is_down(VK_LMENU),
        right_alt = is_down(VK_RMENU)
    }

fn held_mods():<!ref> Mods = mods_of(held_keys())

(* The messages that bring what a key types: a character, or a dead key that waits for the next one. *)
typedef TypedMessages = @{
    char = uint,
    dead = uint
}

(* The next unit the key typed: ~1 when there is no more of them, ~2 for a dead key. *)
typedef TypedUnit = [u:int | ~2 <= u; u < 65536] int(u)

fn typed_next{l:agz}(rest: !AtRest(l) | window: ptr, of_key: TypedMessages):<1> TypedUnit = let
    var message: Message?
    val () = message.hwnd := window
    val () = message.message := 0u
    val () = message.wParam := 0ull
in
    if int_word(PeekMessageW(rest | message, window, of_key.char, of_key.dead, PM_REMOVE)) = 0 then
        ~1
    else if message.message = of_key.char then
        (halves_in(message.wParam)).low
    else
        ~2
end

fn unit_kept{l:agz}{i:nat | i < TYPED_UNITS}(
    rest: !AtRest(l) | at: ptr(l),
    i: int(i),
    unit: Half
):<!wrt> void = let
    prval AT_REST(cell) = rest
    val () = bufn_set(at->units, 2 * i, unit % 256)
    val () = bufn_set(at->units, 2 * i + 1, unit / 256)
    prval () = rest := AT_REST(cell)
in
end

(* What a key typed: how many units, the last of them (0 for none), and whether a dead key came. *)
typedef TypedKey = [n:nat | n <= TYPED_UNITS] @{
    units = int(n),
    last = Half,
    dead = bool
}

(* Those from place n on. What there is no room for stays a message, and comes as characters without a key. *)
fun typed_units{l:agz}{n:nat | n <= TYPED_UNITS} .<TYPED_UNITS-n>. (
    rest: !AtRest(l) | at: ptr(l),
    window: ptr,
    of_key: TypedMessages,
    n: int(n),
    last: Half
):<1> TypedKey =
    if n >= TYPED_UNITS then
        @{units = n, last = last, dead = false}
    else let
        val unit = typed_next(rest | window, of_key)
    in
        if unit >= 0 then let
            val () = unit_kept(rest | at, n, unit)
        in
            typed_units(rest | at, window, of_key, n + 1, unit)
        end else
            @{units = n, last = last, dead = unit = ~2}
    end

(* The first half of a character that came alone, when there is one: it is the first unit of what follows it. *)
fn half_taken{l:agz}(rest: !AtRest(l) | at: ptr(l)):<!wrt> natLte(1) = let
    prval AT_REST(cell) = rest
    val half = at->half
    val () = at->half := 0
    prval () = rest := AT_REST(cell)
in
    if half > 0 then let
        val () = unit_kept(rest | at, 0, half)
    in
        1
    end else
        0
end

(* The units without a first half at their end, which waits for the other one. *)
fn half_left{l:agz}{n:pos | n <= TYPED_UNITS}(
    rest: !AtRest(l) | at: ptr(l),
    n: int(n),
    last: Half
):<!wrt> [k:nat | k <= n] int(k) =
    if is_first_half(last) then let
        prval AT_REST(cell) = rest
        val () = at->half := last
        prval () = rest := AT_REST(cell)
    in
        n - 1
    end else
        n

(* The event, with all of the text, which was made of at most TYPED_UNITS units. *)
fn key_put(ring: !EventRing >> _, event: WindowEvent, text: !Buf):<1> RingAnswer = let
    val () = buf_truncate(text, KEY_TEXT_BYTES)
    val () = buf_index_borrow(text)
    val [n:int] n = bufn_len(text)
    (* always all: it was cut *)
    val k = (if n <= KEY_TEXT_BYTES then n else 0): [k:nat | k <= n; k <= KEY_TEXT_BYTES] int(k)
    val answer = ring_push_key(ring, event, text, k)
    val () = buf_unindex_borrow(text)
in
    answer
end

(* The event of a key, with the first n units as its text. *)
fn key_told{l:agz}{n:nat | n <= TYPED_UNITS}(
    rest: !AtRest(l) | at: ptr(l),
    event: WindowEvent,
    n: int(n)
):<1> void = let
    prval AT_REST(cell) = rest
    val () = buf_clear(at->typed)
    (* half a pair of surrogates typed alone is told as U+FFFD: there is nothing else to tell *)
    val _ = text_of_wide(at->units, n, at->typed)
    val answer = key_put(at->ring, event, at->typed)
    prval () = rest := AT_REST(cell)
in
    ring_answered(answer)
end

(* What a key would type without Control: 0 when that is no single unit. The keyboard is asked as it is with Shift alone
   held, and is told to stay as it is (the flag 4). *)
fn plain_unit(key: VirtualKey, scan: natLt(256), mods: Mods):<!ref,!wrt> Half = let
    var down = @[byte][256] (byte_of_int(0))
    val () =
        if mods.shift then
            down.[VK_SHIFT] := byte_of_int(0x80)
        else
            ()
    var units = @[usint][8] (g0int2uint_int_usint(0))
    val layout = GetKeyboardLayout(0u)
    val n = int_word(ToUnicodeEx(u_of(key), u_of(scan), down, units, 8, 4u, layout))
in
    if n = 1 then
        (halves_of(int_word(g0uint2int_uint_int(g0uint2uint_usint_uint(units.[0]))))).low
    else
        0
end

(* A key that types nothing but changes others. *)
fn modifier_pressed{l:agz}(rest: !AtRest(l) | at: ptr(l), key: VirtualKey):<1> void =
    event_told(
        rest | at,
        key_event(@{key = key, mods = mods_before(held_keys(), key), typed = 0, plain = 0})
    )

fn text_key_pressed{l:agz}(
    rest: !AtRest(l) | at: ptr(l),
    window: ptr,
    key: VirtualKey,
    scan: natLt(256),
    of_key: TypedMessages
):<1> void = let
    val mods = held_mods()
    val before = half_taken(rest | at)
    val typed = typed_units(rest | at, window, of_key, before, 0)
in
    if mods.ctrl then let
        val unit = unit_with_control(key)
        val plain = plain_unit(key, scan, mods)
        val event = key_event(@{key = key, mods = mods, typed = 0, plain = plain})
        val () = unit_kept(rest | at, 0, unit)
    in
        key_told(rest | at, event, (if unit > 0 then 1 else 0): natLte(1))
    end else if typed.last > 0 then let
        val n = typed.units
        val n = (
            if n > 0 then
                half_left(rest | at, n, typed.last)
            else
                0
        ): natLte(TYPED_UNITS)
        val event = key_event(@{key = key, mods = mods, typed = typed.last, plain = 0})
    in
        if n > 0 then
            key_told(rest | at, event, n)
        else
            ()
    end else if typed.dead then
        ()
    else
        key_told(rest | at, key_event(@{key = key, mods = mods, typed = 0, plain = 0}), 0)
end

(* The bit of the pointer word that a key held down sets in every message after the first (bit 30). *)
fn is_again(high: Half):<> bool = (high / 16384) % 2 = 1

(* A key goes down by itself, or while Alt is held: Windows has two messages for it, and two for what it types. *)
datatype KeyMessage =
    | KeyPlain
    | KeyWithAlt

fn is_with_alt(how: KeyMessage):<> bool =
    case+ how of
    | KeyPlain() => false
    | KeyWithAlt() => true

fn typed_as(how: KeyMessage):<> TypedMessages =
    case+ how of
    | KeyPlain() => @{char = u_of(WM_CHAR), dead = u_of(WM_DEADCHAR)}
    | KeyWithAlt() => @{char = u_of(WM_SYSCHAR), dead = u_of(WM_SYSDEADCHAR)}

(* A key goes down. True: that is all there is to it; false: Windows itself acts on the key. *)
fn key_pressed{l:agz}(
    rest: !AtRest(l) | at: ptr(l),
    window: ptr,
    key: VirtualKey,
    high: Half,
    how: KeyMessage
):<1> bool =
    if is_taken(key) then
        false
    else if is_with_alt(how) andalso is_for_system(key) then
        false
    else if is_modifier(key) then let
        val () =
            if is_again(high) then
                ()
            else
                modifier_pressed(rest | at, key)
    in
        true
    end else let
        val () = text_key_pressed(rest | at, window, key, high % 256, typed_as(how))
    in
        true
    end

(* A character no key was found with. *)
fn char_typed{l:agz}(rest: !AtRest(l) | at: ptr(l), unit: Half):<1> void = let
    val before = half_taken(rest | at)
    val () = unit_kept(rest | at, before, unit)
    val n = half_left(rest | at, before + 1, unit)
in
    if n > 0 then
        key_told(rest | at, text_event(), n)
    else
        ()
end

(* ---- The pointer ---- *)

(* Where a message says the pointer is. *)
typedef PointerAt = @{
    x = SignedHalf,
    y = SignedHalf
}

fn pointer_at(word: Halves):<> PointerAt = @{x = half_signed(word.low), y = half_signed(word.high)}

fn moved{l:agz}(rest: !AtRest(l) | at: ptr(l), spot: PointerAt):<1> void = let
    val mods = held_mods()
    prval AT_REST(cell) = rest
    val event = pointer_moved(at->pointer, spot.x, spot.y, mods)
    prval () = rest := AT_REST(cell)
in
    event_told(rest | at, event)
end

(* While a button is held the window is told of the pointer outside it too. *)
fn button_down{l:agz}{b:int}(
    rest: !AtRest(l) | at: ptr(l),
    window: ptr,
    button: PointerButton(b),
    spot: PointerAt
):<1> void = let
    val mods = held_mods()
    prval AT_REST(cell) = rest
    val event = pointer_down(at->pointer, button, spot.x, spot.y, mods)
    prval () = rest := AT_REST(cell)
    val () = event_told(rest | at, event)
    (* the window that had it before is told by Windows *)
    val _ = SetCapture(rest | window)
in
end

fn button_up{l:agz}{b:int}(
    rest: !AtRest(l) | at: ptr(l),
    button: PointerButton(b),
    spot: PointerAt
):<1> void = let
    val mods = held_mods()
    prval AT_REST(cell) = rest
    val event = pointer_up(at->pointer, button, spot.x, spot.y, mods)
    val holds = pointer_holds(at->pointer)
    prval () = rest := AT_REST(cell)
    val () = event_told(rest | at, event)
in
    if holds then
        ()
    else
        call_done(int_word(ReleaseCapture(rest | (**) )))
end

(* Another window has the pointer now, so no button that is let go is told of here: all that are held are let go. *)
fun buttons_let_go{l:agz}{k:nat} .<k>. (rest: !AtRest(l) | at: ptr(l), k: int(k)):<1> void =
    if k > 0 then let
        prval AT_REST(cell) = rest
        val event = pointer_let_go(at->pointer)
        prval () = rest := AT_REST(cell)
        val () = event_told(rest | at, event)
    in
        buttons_let_go(rest | at, k - 1)
    end else
        ()

fun wheel_told{l:agz}{k:nat} .<k>. (
    rest: !AtRest(l) | at: ptr(l),
    event: WindowEvent,
    k: int(k)
):<1> void =
    if k > 0 then let
        val () = event_told(rest | at, event)
    in
        wheel_told(rest | at, event, k - 1)
    end else
        ()

(* The pointer of a wheel message is on the screen. *)
fn wheel_turned{l:agz}(
    rest: !AtRest(l) | at: ptr(l),
    window: ptr,
    turned: SignedHalf,
    spot: PointerAt
):<1> void = let
    var point: Point?
    val () = point.x := spot.x
    val () = point.y := spot.y
    val () = call_done(int_word(ScreenToClient(window, point)))
    val x = half_signed((halves_of(int_word(point.x))).low)
    val y = half_signed((halves_of(int_word(point.y))).low)
    val mods = held_mods()
    prval AT_REST(cell) = rest
    val steps = pointer_wheel(at->pointer, turned)
    prval () = rest := AT_REST(cell)
in
    if steps >= 0 then
        wheel_told(rest | at, wheel_event(WheelAway(), x, y, mods), steps)
    else
        wheel_told(rest | at, wheel_event(WheelNear(), x, y, mods), ~steps)
end

(* ---- The clipboard and the session ---- *)

fn clipboard_left{l:agz}(rest: !AtRest(l) | at: ptr(l)):<!wrt> void = let
    prval AT_REST(cell) = rest
    val () =
        if at->selections.putting then
            ()
        else
            at->selections.clipboard_lost := true
    prval () = rest := AT_REST(cell)
in
end

(* The process may be ended as soon as Windows has its answer. What was typed is in the unsaved copies by then: the program
   writes them while it handles the event. *)
fn session_ended{l:agz}(rest: !AtRest(l) | at: ptr(l)):<!wrt> void = let
    prval AT_REST(cell) = rest
    val () = at->ended := true
    prval () = rest := AT_REST(cell)
in
end

(* ---- Messages ---- *)

fn left_to_windows{l:agz}{m:nat}{p:addr}(
    rest: !AtRest(l), held: !MessageHolds(m, p) | window: ptr,
    message: uint(m),
    w: ullint,
    p: ptr(p)
):<1> llint = let
    prval some = Some_v(rest)
    val answer = DefWindowProcW(some, held | window, message, w, pointer_bytes(p))
    prval Some_v(state) = some
    prval () = rest := state
in
    answer
end

fn resized{l:agz}(rest: !AtRest(l) | at: ptr(l), how: Halves, size: Halves):<1> void =
    if how.low = SIZE_MINIMIZED then
        ()
    else
        event_told(rest | at, size_event(size.low, size.high))

(* What Windows is answered. *)
datatype MessageEnd =
    | AnswerZero
    | AnswerOne
    (* the window has no answer: what Windows does with the message is one *)
    | AnswerOfWindows

fn answered_if(done: bool):<> MessageEnd = if done then AnswerZero() else AnswerOfWindows()

fn message_met{l:agz}(
    rest: !AtRest(l) | at: ptr(l),
    window: ptr,
    message: WindowMessage,
    w: Halves,
    p: Halves
):<1> MessageEnd =
    case+ message of
    | MessageSize() => (resized(rest | at, w, p); AnswerZero())
    | MessagePaint() => (painted(rest | at, window); AnswerZero())
    (* nothing is erased: the frame covers all of it *)
    | MessageErase() => AnswerOne()
    | MessageClose() => (event_told(rest | at, event_bare(KindClose())); AnswerZero())
    | MessageAskEnd() => AnswerOne()
    | MessageEnd() =>
        (
            if w.low <> 0 then
                session_ended(rest | at)
            else
                ();
            AnswerZero()
        )
    | MessageKey() => answered_if(key_pressed(rest | at, window, w.low % 256, p.high, KeyPlain()))
    | MessageAltKey() =>
        answered_if(key_pressed(rest | at, window, w.low % 256, p.high, KeyWithAlt()))
    (* Windows would open the menu of the window when Alt or F10 is let go *)
    | MessageKeyUp() => AnswerZero()
    | MessageChar() => (char_typed(rest | at, w.low); AnswerZero())
    | MessageMove() => (moved(rest | at, pointer_at(p)); AnswerZero())
    | MessageLeftDown() =>
        (button_down(rest | at, window, PointerLeft(), pointer_at(p)); AnswerZero())
    | MessageLeftUp() => (button_up(rest | at, PointerLeft(), pointer_at(p)); AnswerZero())
    | MessageMiddleDown() =>
        (button_down(rest | at, window, PointerMiddle(), pointer_at(p)); AnswerZero())
    | MessageMiddleUp() => (button_up(rest | at, PointerMiddle(), pointer_at(p)); AnswerZero())
    | MessageRightDown() =>
        (button_down(rest | at, window, PointerRight(), pointer_at(p)); AnswerZero())
    | MessageRightUp() => (button_up(rest | at, PointerRight(), pointer_at(p)); AnswerZero())
    | MessageWheel() => let
            val turned = half_signed(w.high)
            val () = wheel_turned(rest | at, window, turned, pointer_at(p))
        in
            AnswerZero()
        end
    | MessageCaptureLost() => (buttons_let_go(rest | at, 3); AnswerZero())
    | MessageClipboardLost() => (clipboard_left(rest | at); AnswerZero())
    | MessageOther() => AnswerOfWindows()

(* The two messages that bring a structure, WM_GETMINMAXINFO and WM_DPICHANGED (window_c.sats, MessageHolds), and then
   the others. *)
fn message_done{l:agz}{m:nat}{p:addr}(
    rest: !AtRest(l), held: !MessageHolds(m, p) | at: ptr(l),
    window: ptr,
    message: uint(m),
    w: ullint,
    p: ptr(p)
):<1> llint =
    if message = 0x0024u then let
        prval HoldsLimits(there) = held
        val () = limits_set(window, !p)
        prval () = held := HoldsLimits(there)
    in
        0LL
    end else if message = 0x02E0u then let
        prval HoldsPlace(there) = held
        val () = place_taken(rest | window, !p)
        prval () = held := HoldsPlace(there)
    in
        0LL
    end else let
        val number = halves_of(int_word(g0uint2int_uint_int(message)))
        val kind = message_of(number.low)
        val word = halves_in(pointer_bytes(p))
    in
        case+ message_met(rest | at, window, kind, halves_in(w), word) of
        | AnswerZero() => 0LL
        | AnswerOne() => 1LL
        | AnswerOfWindows() => left_to_windows(rest, held | window, message, w, p)
    end

implement window_function(held | window, message, w, p) = let
    var name = @[usint][CELL_NAME_UNITS] (g0int2uint_int_usint(0))
    val () = cell_named(name)
    val (rest, back | at) = GetPropW(window, name)
in
    if ptr_is_null(at) then let
        val answer = DefWindowProcW(rest, held | window, message, w, pointer_bytes(p))
        prval () = back(rest)
    in
        answer
    end else let
        prval Some_v(state) = rest
        val answer = message_done(state, held | at, window, message, w, p)
        prval () = back(Some_v(state))
    in
        answer
    end
end
