(* What the window of Windows decides without Windows: the words and the messages (win_win32/w32_message.sats), the keys
   (win_win32/w32_keys.sats), the ring of events (win_win32/event_ring.sats) and the text of the clipboard
   (win_win32/clip_text.sats). It runs on every system. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win_win32/clip_text.sats"
staload "win_win32/event_ring.sats"
staload "win_win32/w32_keys.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/w32_numbers.sats"

(* One failed check, named. *)
fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

fn is_event(e: WindowEvent, kind: EvKind, x: int, y: int): bool =
    is_kind_ev(e.kind, kind) andalso e.x = x andalso e.y = y

fn is_none(e: WindowEvent): bool = is_kind_ev(e.kind, KindNone())

fn button_number(button: ButtonRead): int =
    case+ button of
    | ReadLeft() => 1
    | ReadMiddle() => 2
    | ReadRight() => 3
    | ReadWheelUp() => 4
    | ReadWheelDown() => 5
    | ReadNoButton() => 0

fn no_mods(): Mods = @{ctrl = false, shift = false, alt = false}

(* ---- Words ---- *)

fn halves_are{v:int | I32_MIN <= v; v <= I32_MAX}(v: int(v), low: int, high: int): bool = let
    val h = halves_of(v)
in
    h.low = low andalso h.high = high
end

fn words_wrong(): Nat =
    check("0", halves_are(0, 0, 0))
        + check("both halves", halves_are(0x12345678, 0x5678, 0x1234))
        + check("the greatest", halves_are(0x7FFFFFFF, 0xFFFF, 0x7FFF))
        + check("all bits", halves_are(~1, 0xFFFF, 0xFFFF))
        + check("the top bit", halves_are(~0x7FFFFFFF - 1, 0, 0x8000))
        + check("a point left of the window", halves_are(~65531, 5, 0xFFFF))
        + check("signed ~1", half_signed(0xFFFF) = ~1)
        + check("signed least", half_signed(0x8000) = ~32768)
        + check("signed greatest", half_signed(0x7FFF) = 32767)
        + check("first half of a pair", is_first_half(0xD83D))
        + check("second half of a pair", not(is_first_half(0xDE00)))
        + check("a unit by itself", not(is_first_half(0xE000)))

(* ---- Messages ---- *)

fn message_number(message: WindowMessage): int =
    case+ message of
    | MessageSize() => WM_SIZE
    | MessagePaint() => WM_PAINT
    | MessageErase() => WM_ERASEBKGND
    | MessageClose() => WM_CLOSE
    | MessageAskEnd() => WM_QUERYENDSESSION
    | MessageEnd() => WM_ENDSESSION
    | MessageKey() => WM_KEYDOWN
    | MessageAltKey() => WM_SYSKEYDOWN
    | MessageKeyUp() => WM_KEYUP
    | MessageChar() => WM_CHAR
    | MessageMove() => WM_MOUSEMOVE
    | MessageLeftDown() => WM_LBUTTONDOWN
    | MessageLeftUp() => WM_LBUTTONUP
    | MessageMiddleDown() => WM_MBUTTONDOWN
    | MessageMiddleUp() => WM_MBUTTONUP
    | MessageRightDown() => WM_RBUTTONDOWN
    | MessageRightUp() => WM_RBUTTONUP
    | MessageWheel() => WM_MOUSEWHEEL
    | MessageCaptureLost() => WM_CAPTURECHANGED
    | MessageClipboardLost() => WM_DESTROYCLIPBOARD
    | MessageOther() => ~1

(* How many numbers below 65536 are one of the messages, each of its own number; WM_SYSKEYUP is the one that is told as
   another. *)
fun messages_known{n:nat | n <= 65536} .<65536-n>. (n: int(n), known: Nat): Nat =
    if n >= 65536 then
        known
    else let
        val told = message_number(message_of(n))
        val same = told = n orelse (n = WM_SYSKEYUP andalso told = WM_KEYUP)
    in
        if told = ~1 then
            messages_known(n + 1, known)
        else if same then
            messages_known(n + 1, known + 1)
        else
            messages_known(n + 1, known + 1000)
    end

(* ---- The pointer ---- *)

fn pointer_wrong(): Nat = let
    var pointer = pointer_new()
    val moved = pointer_moved(pointer, 5, ~7, no_mods())
    val again = pointer_moved(pointer, 5, ~7, no_mods())
    val with_shift = pointer_moved(pointer, 5, ~7, @{ctrl = false, shift = true, alt = false})
    val stray = pointer_up(pointer, PointerLeft(), 5, 5, no_mods())
    val left = pointer_down(pointer, PointerLeft(), 6, 6, no_mods())
    val right = pointer_down(pointer, PointerRight(), 6, 6, no_mods())
    val left_up = pointer_up(pointer, PointerLeft(), 8, 9, no_mods())
    val holds = pointer_holds(pointer)
    val _ = pointer_down(pointer, PointerMiddle(), 8, 9, no_mods())
    val first = pointer_let_go(pointer)
    val second = pointer_let_go(pointer)
    val third = pointer_let_go(pointer)
in
    check("a motion", is_event(moved, KindMotion(), 5, ~7))
        + check("the same place again", is_none(again))
        + check("the same place with Shift", is_event(with_shift, KindMotion(), 5, ~7))
        + check("a button that was not down", is_none(stray))
        + check(
            "left down",
            is_event(left, KindDown(), 6, 6) andalso button_number(left.button) = 1
        )
        + check("right down", button_number(right.button) = 3)
        + check(
            "left up",
            is_event(left_up, KindUp(), 8, 9) andalso button_number(left_up.button) = 1
        )
        + check("right is held still", holds)
        + check(
            "middle let go",
            is_event(first, KindUp(), 8, 9) andalso button_number(first.button) = 2
        )
        + check("right let go", button_number(second.button) = 3)
        + check("none is held", is_none(third) andalso not(pointer_holds(pointer)))
end

fn steps_are(pointer: &PointerState >> _, turned: SignedHalf, wanted: int): bool =
    pointer_wheel(pointer, turned) = wanted

fn wheel_wrong(): Nat = let
    var pointer = pointer_new()
    val a = steps_are(pointer, 120, 1)
    val b = steps_are(pointer, ~360, ~3)
    val c = steps_are(pointer, 50, 0)
    val d = steps_are(pointer, 50, 0)
    val e = steps_are(pointer, 50, 1)
    (* 30 are left; the other way begins anew *)
    val f = steps_are(pointer, ~119, 0)
    val g = steps_are(pointer, ~1, ~1)
    val h = steps_are(pointer, 32767, 273)
    val i = steps_are(pointer, 0, 0)
    val j = steps_are(pointer, 113, 1)
    val k = steps_are(pointer, ~32768, ~273)
in
    check("a step", a)
        + check("three steps back", b)
        + check("a part", c)
        + check("two parts", d)
        + check("three parts are a step", e)
        + check("the other way", f)
        + check("the last bit of a step", g)
        + check("the most there is", h)
        + check("no turn", i)
        + check("the rest is kept", j)
        + check("the least there is", k)
end

fn sizes_wrong(): Nat =
    check("a size", is_event(size_event(800, 600), KindResize(), 800, 600))
        + check("no width", is_none(size_event(0, 600)))
        + check("no height", is_none(size_event(800, 0)))

(* ---- Waiting ---- *)

fn wait_number(ending: WaitEnd): int =
    case+ ending of
    | WaitFirst() => 1
    | WaitSecond() => 2
    | WaitMessage() => 3
    | WaitNothing() => 0
    | WaitBroken() => ~1

fn waits_wrong(): Nat =
    check("the first of two", wait_number(wait_end_of(0, 2)) = 1)
        + check("the second of two", wait_number(wait_end_of(1, 2)) = 2)
        + check("a message with two", wait_number(wait_end_of(2, 2)) = 3)
        + check("a message with one", wait_number(wait_end_of(1, 1)) = 3)
        + check("a message with none", wait_number(wait_end_of(0, 0)) = 3)
        + check("the time is over", wait_number(wait_end_of(WAIT_TIMEOUT, 2)) = 0)
        + check("given up by its owner", wait_number(wait_end_of(WAIT_ABANDONED_0, 2)) = ~1)
        + check("failed", wait_number(wait_end_of(WAIT_FAILED, 0)) = ~1)

(* ---- Keys ---- *)

fn mods_are(m: Mods, ctrl: bool, shift: bool, alt: bool): bool =
    m.ctrl = ctrl andalso m.shift = shift andalso m.alt = alt

fn held(shift: bool, lctrl: bool, rctrl: bool, lalt: bool, ralt: bool): HeldKeys =
    @{shift = shift, left_control = lctrl, right_control = rctrl, left_alt = lalt, right_alt = ralt}

fn mods_wrong(): Nat =
    check("none", mods_are(mods_of(held(false, false, false, false, false)), false, false, false))
        + check(
            "AltGr",
            mods_are(mods_of(held(false, true, false, false, true)), false, false, false)
        )
        + check(
            "AltGr with Shift",
            mods_are(mods_of(held(true, true, false, false, true)), false, true, false)
        )
        + check(
            "AltGr with the right Control",
            mods_are(mods_of(held(false, true, true, false, true)), true, false, false)
        )
        + check(
            "the right Alt alone",
            mods_are(mods_of(held(false, false, false, false, true)), false, false, true)
        )
        + check(
            "Control and Alt",
            mods_are(mods_of(held(false, true, false, true, false)), true, false, true)
        )
        + check(
            "Control itself",
            mods_are(
                mods_before(held(true, true, false, false, false), VK_CONTROL),
                false,
                true,
                false
            )
        )

(* The key and the letter of a pressed key. *)
fn key_is(key: VirtualKey, ctrl: bool, typed: Half, plain: Half, id: int, letter: int): bool = let
    val mods = @{ctrl = ctrl, shift = false, alt = false}: Mods
    val e = key_event(@{key = key, mods = mods, typed = typed, plain = plain})
in
    is_kind_ev(e.kind, KindKey())
        andalso e.key = id
        andalso e.letter = letter
        andalso e.mods.ctrl = ctrl
end

fn keys_wrong(): Nat =
    check("a", key_is(65, false, 97, 0, 97, 97))
        + check("A", key_is(65, false, 65, 0, 97, 97))
        + check("7", key_is(55, false, 55, 0, 55, 55))
        + check("a dotless i", key_is(73, false, 0x131, 0, 0, 0))
        + check("Control and a dotless i", key_is(73, true, 0, 0x131, 105, 105))
        + check("Control by the layout", key_is(81, true, 0, 97, 97, 97))
        + check("Control on an Arabic key", key_is(67, true, 0, 0x624, 99, 99))
        + check("Control on an Arabic key of no letter", key_is(0xBA, true, 0, 0x643, 0, 0))
        + check("an Arabic key", key_is(67, false, 0x624, 0, 0, 0))
        + check("a digit of the number pad", key_is(0x65, false, 53, 0, 0, 0))
        + check("a sign of the number pad", key_is(0x6F, false, 47, 0, 0, 0))
        + check("Return", key_is(VK_RETURN, false, 13, 0, key_code(KeyReturn()), 0))
        + check("Left", key_is(VK_LEFT, true, 0, 0, key_code(KeyLeft()), 0))
        + check("Page Down", key_is(VK_NEXT, false, 0, 0, key_code(KeyPageDown()), 0))
        + check("F1", key_is(VK_F1, false, 0, 0, 272, 0))
        + check("F12", key_is(VK_F12, false, 0, 0, 283, 0))
        + check("F13", key_is(0x7C, false, 0, 0, 0, 0))
        + check("Shift only changes others", is_modifier(VK_SHIFT) andalso is_modifier(VK_RMENU))
        + check("a letter does not", not(is_modifier(65)))
        + check(
            "Alt and F4 is of the system",
            is_for_system(VK_F4) andalso not(is_for_system(VK_F1))
        )
        + check("an input method", is_taken(VK_PROCESSKEY))
        + check("Control and Return", unit_with_control(VK_RETURN) = 13)
        + check("Control and the space bar", unit_with_control(VK_SPACE) = 0)

(* ---- The ring ---- *)

fn key_numbered(k: natLte(283)): WindowEvent =
    @{
        kind = KindKey(),
        x = 0,
        y = 0,
        button = ReadNoButton(),
        mods = no_mods(),
        key = k,
        letter = 0
    }

fn motion(x: natLt(1000)): WindowEvent =
    @{
        kind = KindMotion(),
        x = x,
        y = 0,
        button = ReadNoButton(),
        mods = no_mods(),
        key = 0,
        letter = 0
    }

fn added(ring: !EventRing >> _, e: WindowEvent): bool =
    case+ ring_push(ring, e) of
    | RingHas() => true
    | RingFull() => false

(* The byte a key of a number types here. *)
fn byte_of_key(k: Nat): ByteValue = let
    val b = airlock_int(k mod 251)
in
    if b < 0 then 0 else if b < 256 then b else 0
end

fn key_after{i:nat | i <= 283}(i: int(i)): natLte(283) = if i < 283 then i + 1 else 0

fun keys_added{k:nat} .<k>. (
    ring: !EventRing >> _,
    text: !BufN(64),
    left: int(k),
    i: natLte(283)
): void =
    if left > 0 then let
        val () = bufn_set(text, 0, byte_of_key(i))
        val () = bufn_set(text, 63, byte_of_key(i))
        val _ = ring_push_key(ring, key_numbered(i), text, 64)
    in
        keys_added(ring, text, left - 1, key_after(i))
    end else
        ()

(* How many of the keys come out in another order, or with another text. *)
fun keys_wrong_out{k:nat} .<k>. (
    ring: !EventRing >> _,
    text: !BufN(64),
    left: int(k),
    i: natLte(283),
    wrong: Nat
): Nat =
    if left = 0 then
        wrong
    else let
        val slot = ring_take(ring, text)
        val b = byte_of_key(i)
        val same =
            slot.event.key = i
                andalso slot.typed = 64
                andalso bufn_get(text, 0) = b
                andalso bufn_get(text, 63) = b
    in
        keys_wrong_out(ring, text, left - 1, key_after(i), wrong + test_miss(same))
    end

fn ring_order_wrong(): Nat = let
    val ring = ring_make(3)
    val text = bufn_make(64)
    (* the first one is not at the first place when the ring grows *)
    val () = keys_added(ring, text, 2, 0)
    val before = keys_wrong_out(ring, text, 2, 0, 0)
    val () = keys_added(ring, text, 5000, 0)
    val count = ring_count(ring)
    val after = keys_wrong_out(ring, text, 5000, 0, 0)
    val empty = ring_take(ring, text)
    val () = ring_free(ring)
    val () = bufn_free(text)
in
    check("5000 keys wait", count = 5000)
        + check("two keys and their text", before = 0)
        + check("5000 keys and their text", after = 0)
        + check("then there is none", is_none(empty.event))
end

fn ring_merge_wrong(): Nat = let
    val ring = ring_make(2)
    val text = bufn_make(64)
    val a = added(ring, motion(1))
    val b = added(ring, motion(2))
    val c = added(ring, size_event(10, 10))
    val d = added(ring, size_event(20, 20))
    val e = added(ring, motion(3))
    val f = added(ring, key_numbered(7))
    val g = added(ring, key_numbered(7))
    val h = added(ring, motion(4))
    val i = added(ring, event_bare(KindNone()))
    val count = ring_count(ring)
    val first = ring_take(ring, text)
    val second = ring_take(ring, text)
    val third = ring_take(ring, text)
    val fourth = ring_take(ring, text)
    val fifth = ring_take(ring, text)
    val sixth = ring_take(ring, text)
    val () = ring_free(ring)
    val () = bufn_free(text)
in
    check(
        "all are taken in",
        a andalso b andalso c andalso d andalso e andalso f andalso g andalso h andalso i
    )
        + check("six are left of nine", count = 6)
        + check("the last of two motions", is_event(first.event, KindMotion(), 2, 0))
        + check("the last of two sizes", is_event(second.event, KindResize(), 20, 20))
        + check("a motion after another event", is_event(third.event, KindMotion(), 3, 0))
        + check("two equal keys are two", fourth.event.key = 7 andalso fifth.event.key = 7)
        + check("the last motion", is_event(sixth.event, KindMotion(), 4, 0))
end

(* ---- The clipboard ---- *)

fn buf_is(b: !Buf, wanted: string): bool =
    buf_len(b) = cstr_len(wanted) andalso buf_has_str_at(b, 0, wanted)

fn for_windows(text: string, wanted: string): bool = let
    var b: Buf = buf_make(4)
    val () = buf_push_cstr(b, text)
    val lines = text_for_windows(b)
    val ok = buf_is(lines, wanted)
    val () = buf_free(lines)
    val () = buf_free(b)
in
    ok
end

fn is_cut{n:nat}(taken: TextTaken(n)): bool =
    case+ taken of
    | TextWhole() => false
    | TextCut() => true

fn from_windows{c:pos | c <= 100}(text: string, cap: int(c), wanted: string, cut: bool): bool = let
    var b: Buf = buf_make(4)
    val () = buf_push_cstr(b, text)
    val dst = bufn_make(cap)
    val @(taken, n) = text_from_windows(b, dst, cap)
    val () = bufn_set_len(dst, n)
    val dst = buf_index_close(dst)
    val ok = buf_is(dst, wanted) andalso is_cut(taken) = cut
    val () = buf_free(dst)
    val () = buf_free(b)
in
    ok
end

fn units_wrong(): Nat = let
    val b = bufn_make(8)
    val none = units_before_zero(b, 0)
    val zero = units_before_zero(b, 8)
    val () = bufn_set(b, 0, 65)
    val () = bufn_set(b, 3, 1)
    val two = units_before_zero(b, 8)
    val odd = units_before_zero(b, 3)
    val () = bufn_set(b, 4, 1)
    val () = bufn_set(b, 6, 1)
    val all = units_before_zero(b, 8)
    val () = bufn_free(b)
in
    check("no bytes", none = 0)
        + check("a unit of 0 first", zero = 0)
        + check("a unit whose lower byte is 0", two = 2)
        + check("half a unit at the end", odd = 1)
        + check("no unit of 0", all = 4)
end

fn text_wrong(): Nat =
    check("nothing", for_windows("", ""))
        + check("lines", for_windows("a\nb\n\nc", "a\r\nb\r\n\r\nc"))
        + check("lines of Windows stay", for_windows("a\r\nb\n", "a\r\nb\r\n"))
        + check("a line feed first", for_windows("\n", "\r\n"))
        + check("back", from_windows("a\r\nb\r\n\r\nc", 100, "a\nb\n\nc", false))
        + check("a return alone stays", from_windows("a\rb\r", 100, "a\rb\r", false))
        + check("two returns", from_windows("a\r\r\n", 100, "a\r\n", false))
        + check("just enough room", from_windows("a\r\nb", 3, "a\nb", false))
        + check("too little room", from_windows("abcd", 3, "abc", true))
        + check("no half a character", from_windows("aış", 4, "aı", true))
        + check("no quarter of one", from_windows("ab😀", 5, "ab", true))

implement main() = let
    val known = messages_known(0, 0)
    val wrong =
        words_wrong()
            + check("twenty messages, and the key of Alt that goes up", known = 21)
            + pointer_wrong()
            + wheel_wrong()
            + sizes_wrong()
            + waits_wrong()
            + mods_wrong()
            + keys_wrong()
            + ring_order_wrong()
            + ring_merge_wrong()
            + units_wrong()
            + text_wrong()
    val live = mem_live()
    val () = println!("event=w32_pure_contracts wrong=", wrong, " live=", live)
in
    if wrong > 0 then 1 else if live = 0 then 0 else 1
end
