(* The pure decoder of X11 events (win_x11/x11_decode.sats), against the numbers of the X11 protocol and of
   keysymdef.h, which are written out here:
   - the modifiers of a state word over all 2^13 words the server can report: control, shift and alt are
     the bits of 4, 1 and 8 taken by division, and no other bit (the locks, the other modifiers, the held
     buttons) changes them;
   - the kind of every event number, known or not;
   - the key and the letter of every key symbol up to 2^17, and of some that no int holds;
   - the kind and the button of a press and a release of every button;
   - what an exposed part, a client message, a resize, a motion and a selection event become, and that a
     coordinate outside PX_MAX is told as refused;
   - how many of the bytes a key typed count: none of a text that was longer than the room. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/win_events.sats"
staload "win_x11/x11_decode.sats"

#define STATE_WORDS 8192
#define EVENT_NUMBERS 64
#define SYMBOLS 131072

fn has_bit{n:nat}{p:pos}(n: int(n), place: int(p)): bool = (n / place) mod 2 = 1

fn same(a: bool, b: bool): bool = if a then b else ~b

(* ---- Modifiers ---- *)

fn mods_are(mods: Mods, ctrl: bool, shift: bool, alt: bool): bool =
    same(mods.ctrl, ctrl) andalso same(mods.shift, shift) andalso same(mods.alt, alt)

fun mods_wrong{n:nat | n <= STATE_WORDS} .<STATE_WORDS-n>. (n: int(n), wrong: Nat): Nat =
    if n < STATE_WORDS then let
        val mods = x11_mods_of(g0int2uint_int_uint(n))
        val ok = mods_are(mods, has_bit(n, 4), has_bit(n, 1), has_bit(n, 8))
    in
        mods_wrong(n + 1, wrong + test_miss(ok))
    end else
        wrong

(* ---- Event numbers ---- *)

(* The number X.h gives the event; 0 for the ones the window does nothing for. *)
fn event_number(event: X11Event): int =
    case+ event of
    | EventKeyPress() => 2
    | EventButtonPress() => 4
    | EventButtonRelease() => 5
    | EventMotion() => 6
    | EventExpose() => 12
    | EventConfigure() => 22
    | EventSelectionClear() => 29
    | EventSelectionRequest() => 30
    | EventSelectionNotify() => 31
    | EventClient() => 33
    | EventOther() => 0

fn is_acted_on(n: int): bool =
    n = 2
        orelse (n >= 4 andalso n <= 6)
        orelse n = 12
        orelse n = 22
        orelse (n >= 29 andalso n <= 31)
        orelse n = 33

fun events_wrong{n:int | n <= EVENT_NUMBERS} .<EVENT_NUMBERS-n>. (n: int(n), wrong: Nat): Nat =
    if n < EVENT_NUMBERS then let
        val told = event_number(x11_event_of(n))
        val ok = told = (if is_acted_on(n) then n else 0)
    in
        events_wrong(n + 1, wrong + test_miss(ok))
    end else
        wrong

(* ---- Key symbols ---- *)

fn is_one_of(k: int, a: int, b: int): bool = k = a orelse k = b

(* The key of a symbol above the ASCII characters: the symbol of the main key, that of the number pad. *)
fn named_symbol(k: int): int =
    if is_one_of(k, 0xff51, 0xff96) then
        257
    else if is_one_of(k, 0xff53, 0xff98) then
        258
    else if is_one_of(k, 0xff52, 0xff97) then
        259
    else if is_one_of(k, 0xff54, 0xff99) then
        260
    else if k = 0xff08 then
        261
    else if is_one_of(k, 0xffff, 0xff9f) then
        262
    else if is_one_of(k, 0xff50, 0xff95) then
        263
    else if is_one_of(k, 0xff57, 0xff9c) then
        264
    else if is_one_of(k, 0xff0d, 0xff8d) then
        265
    else if is_one_of(k, 0xff09, 0xff89) orelse k = 0xfe20 then
        266
    else if k = 0xff1b then
        267
    else if is_one_of(k, 0xff55, 0xff9a) then
        268
    else if is_one_of(k, 0xff56, 0xff9b) then
        269
    else if k >= 0xffbe andalso k <= 0xffc9 then
        272 + (k - 0xffbe)
    else
        0

fn key_expected(k: int): int =
    if k >= 0x41 andalso k <= 0x5a then
        k + 32
    else if k >= 0x20 andalso k <= 0x7e then
        k
    else
        named_symbol(k)

fn letter_expected(k: int): int =
    if k >= 0x41 andalso k <= 0x5a then
        k + 32
    else if (k >= 0x61 andalso k <= 0x7a) orelse (k >= 0x30 andalso k <= 0x39) then
        k
    else
        0

fun symbols_wrong{n:nat | n <= SYMBOLS} .<SYMBOLS-n>. (n: int(n), wrong: Nat): Nat =
    if n < SYMBOLS then let
        val symbol = g0int2uint_int_ulint(n)
        val ok =
            x11_key_of(symbol) = key_expected(n) andalso x11_letter_of(symbol) = letter_expected(n)
    in
        symbols_wrong(n + 1, wrong + test_miss(ok))
    end else
        wrong

fn no_key(symbol: ulint): Nat = test_miss(x11_key_of(symbol) = 0 andalso x11_letter_of(symbol) = 0)

(* A letter beyond Latin-1, a key of a media keyboard, and words no int holds, two of which are the symbol
   of A in their low half. *)
fn far_symbols_wrong(): Nat =
    no_key(0x1000131UL)
        + no_key(0x1008FF13UL)
        + no_key(0x7FFFFFFFUL)
        + no_key(0x80000041UL)
        + no_key(0x100000041UL)
        + no_key(0xFFFFFFFFFFFFFFFFUL)

(* ---- Whole events ---- *)

fn button_code(button: ButtonRead): int =
    case+ button of
    | ReadNoButton() => 0
    | ReadLeft() => 1
    | ReadMiddle() => 2
    | ReadRight() => 3
    | ReadWheelUp() => 4
    | ReadWheelDown() => 5

typedef Told = @{
    kind = EvKind,
    x = int,
    y = int,
    button = int,
    key = int,
    letter = int
}

fn is_told(ev: RawEvent, told: Told): bool =
    is_kind_ev(ev.kind, told.kind)
        andalso ev.x = told.x
        andalso ev.y = told.y
        andalso button_code(ev.button) = told.button
        andalso ev.key = told.key
        andalso ev.letter = told.letter

fn is_unheld(ev: RawEvent): bool = mods_are(ev.mods, false, false, false)

(* Nothing but a kind. *)
fn is_bare(ev: RawEvent, kind: EvKind): bool =
    is_unheld(ev) andalso is_told(ev, @{kind = kind, x = 0, y = 0, button = 0, key = 0, letter = 0})

(* Of a button at (7, ~9) with control held: the event of the kind, or nothing for a button with none. *)
fn is_button(ev: RawEvent, kind: EvKind, button: int): bool =
    mods_are(ev.mods, true, false, false)
        andalso is_told(ev, @{kind = kind, x = 7, y = ~9, button = button, key = 0, letter = 0})

fn button_wrong(n: int): Nat = let
    val b = g0int2uint_int_uint(n)
    val press = x11_press(7, ~9, 4u, b)
    val release = x11_release(7, ~9, 4u, b)
in
    if n >= 0 andalso n <= 3 then
        test_miss(is_button(press, KindDown(), n)) + test_miss(is_button(release, KindUp(), n))
    else if n = 4 orelse n = 5 then
        test_miss(is_button(press, KindWheel(), n)) + test_miss(is_bare(release, KindNone()))
    else
        test_miss(is_bare(press, KindNone())) + test_miss(is_bare(release, KindNone()))
end

fun buttons_wrong{n:int | n <= 40} .<40-n>. (n: int(n), wrong: Nat): Nat =
    if n < 40 then
        buttons_wrong(n + 1, wrong + button_wrong(n))
    else
        wrong

(* PX_REJECTED, beyond PX_MAX = 16777216 either side. *)
#define FAR 16777217

fn events_told_wrong(): Nat =
    test_miss(is_bare(x11_nothing(), KindNone()))
        + test_miss(is_bare(x11_expose(0), KindExpose()))
        + test_miss(is_bare(x11_expose(1), KindNone()))
        + test_miss(is_bare(x11_expose(~1), KindNone()))
        + test_miss(is_bare(x11_client(77UL, 77UL), KindClose()))
        + test_miss(is_bare(x11_client(78UL, 77UL), KindNone()))
        + test_miss(is_bare(x11_selection_asked(), KindSelReq()))
        + test_miss(is_bare(x11_selection_told(), KindSelNotify()))
        + test_miss(is_bare(x11_selection_lost(), KindSelClear()))

fn words_told_wrong(): Nat = let
    val moved = x11_motion(~3, 16777216, 9u)
    val sized = x11_resize(1200, FAR)
    val typed = x11_key(5, ~FAR, 8u, 0x51UL)
in
    test_miss(is_told(
        moved,
        @{kind = KindMotion(), x = ~3, y = 16777216, button = 0, key = 0, letter = 0}
    ))
        + test_miss(mods_are(moved.mods, false, true, true))
        + test_miss(is_told(
            sized,
            @{kind = KindResize(), x = 1200, y = ~FAR, button = 0, key = 0, letter = 0}
        ))
        + test_miss(is_unheld(sized))
        + test_miss(is_told(
            typed,
            @{kind = KindKey(), x = 5, y = ~FAR, button = 0, key = 113, letter = 113}
        ))
        + test_miss(mods_are(typed.mods, false, false, true))
end

(* ---- Typed text ---- *)

(* The room is 63 bytes; Xlib counts what a longer text would need and writes none of it. *)
fun counts_wrong{n:int | n <= 200} .<200-n>. (n: int(n), wrong: Nat): Nat =
    if n < 200 then let
        val expected = (if n >= 0 andalso n <= 63 then n else 0): int
    in
        counts_wrong(n + 1, wrong + test_miss(x11_text_count(n) = expected))
    end else
        wrong

implement main() = let
    val errors = mods_wrong(0, 0)
    val () = println!("event=x11_decode_contract words=", STATE_WORDS, " errors=", errors)
    val events = events_wrong(~4, 0)
    val () = println!("event=x11_event_contract numbers=", EVENT_NUMBERS, " errors=", events)
    val symbols = symbols_wrong(0, 0) + far_symbols_wrong()
    val () = println!("event=x11_key_contract symbols=", SYMBOLS, " errors=", symbols)
    val told = buttons_wrong(~2, 0) + events_told_wrong() + words_told_wrong()
    val () = println!("event=x11_told_contract errors=", told)
    val counts = counts_wrong(~100, 0) + test_miss(x11_text_count(2147483647) = 0)
    val () = println!("event=x11_text_contract errors=", counts)
in
    if errors + events + symbols + told + counts = 0 then
        0
    else
        1
end
