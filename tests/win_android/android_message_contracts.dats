(* What the window of Android decides without Android: the messages of its Java side
   (win_android/android_message.sats). It runs on every system. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/event_ring.sats"
staload "win/system_news.sats"
staload "win/text_field.sats"
staload "win/touch.sats"
staload "win_android/android_message.sats"
#include "foundation/checked_ix.hats"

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

fn told_with(kind: int, x: int, y: int, text_bytes: int): Told = let
    val message = bufn_make(MESSAGE_BYTES)
    val () = bufn_set32(message, 0, int_word(kind))
    val () = bufn_set32(message, 1, int_word(x))
    val () = bufn_set32(message, 2, int_word(y))
    val () = bufn_set32(message, 3, int_word(text_bytes))
    val read = told_of(message)
    val () = bufn_free(message)
in
    read
end

fn told(kind: int, x: int, y: int): Told = told_with(kind, x, y, 0)

fn is_surface_of(kind: int, x: int, y: int, told_density: int, density: int): bool =
    case+ told_with(kind, x, y, told_density) of
    | ~ToldSurface(fit) => fit.w = x andalso fit.h = y andalso fit.density = density
    | ~ToldSurfaceGone() => false
    | ~ToldEvent(_) => false
    | ~ToldKey(_, _) => false
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldNonsense() => false

fn is_surface(kind: int, x: int, y: int): bool = is_surface_of(kind, x, y, 168, 168)

fn is_gone(kind: int): bool =
    case+ told(kind, 0, 0) of
    | ~ToldSurfaceGone() => true
    | ~ToldSurface(_) => false
    | ~ToldEvent(_) => false
    | ~ToldKey(_, _) => false
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldNonsense() => false

fn is_nonsense(kind: int, x: int, y: int): bool =
    case+ told(kind, x, y) of
    | ~ToldKey(_, _) => false
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldNonsense() => true
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldEvent(_) => false

fn button_number(button: ButtonRead): int =
    case+ button of
    | ReadLeft() => 1
    | ReadMiddle() => 2
    | ReadRight() => 3
    | ReadWheelUp() => 4
    | ReadWheelDown() => 5
    | ReadNoButton() => 0

(* The message at x, y is this event, at that place. *)
fn is_event(told_kind: int, x: int, y: int, kind: EvKind, button: int, at_x: int, at_y: int): bool =
    case+ told(told_kind, x, y) of
    | ~ToldEvent(e) =>
        is_kind_ev(e.kind, kind)
            andalso button_number(e.button) = button
            andalso e.x = at_x
            andalso e.y = at_y
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldKey(_, _) => false
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldNonsense() => false

fn surfaces_wrong(): Nat =
    check("a surface", is_surface(1, 411, 731))
        + check("the smallest surface", is_surface(1, 1, 1))
        + check("the largest surface", is_surface(1, 16777216, 16777216))
        + check("no width", is_nonsense(1, 0, 731))
        + check("no height", is_nonsense(1, 411, 0))
        + check("a width below nothing", is_nonsense(1, ~5, 731))
        + check("too wide", is_nonsense(1, 16777217, 731))
        + check("too high", is_nonsense(1, 411, 0x7FFFFFFF))
        + check("the surface is gone", is_gone(2))

fn events_wrong(): Nat =
    check("the finger is there", is_event(3, 7, 9, KindMotion(), 0, 7, 9))
        + check("a press", is_event(4, 7, 9, KindDown(), 1, 7, 9))
        + check("its end", is_event(5, 7, 9, KindUp(), 1, 7, 9))
        + check("a wheel up", is_event(6, 7, 9, KindWheel(), 4, 7, 9))
        + check("a wheel down", is_event(7, 7, 9, KindWheel(), 5, 7, 9))
        + check("left of the surface", is_event(3, ~3, 9, KindMotion(), 0, ~3, 9))
        + check("a place no screen has", is_event(3, 0x7FFFFFFF, 9, KindMotion(), 0, ~16777217, 9))
        + check("the end", is_event(8, 0, 0, KindClose(), 0, 0, 0))

fn nonsense_wrong(): Nat =
    check("no kind", is_nonsense(0, 7, 9))
        + check("a kind after the last", is_nonsense(22, 7, 9))
        + check("a kind below nothing", is_nonsense(~1, 7, 9))

(* ---- News of the system ---- *)

fn text_of(text: string): Option_vt(Buf) = Some_vt(need_path(text))

fn no_text(): Option_vt(Buf) = None_vt()

(* The news as one word; the folder's is its path. *)
fn news_word(news: SystemNews): Buf = let
    var b: Buf = buf_make(16)
    val () = (
        case+ news of
        | ~NewsNone() => buf_push_cstr(b, "none")
        | ~NewsRest() => buf_push_cstr(b, "rest")
        | ~NewsFront() => buf_push_cstr(b, "front")
        | ~NewsBack() => buf_push_cstr(b, "back")
        | ~NewsFolder(path) => let
                val () = buf_push_cstr(b, "folder ")
                val () = buf_push_cstr(b, buf_cstr(path))
            in
                buf_free(path)
            end
        | ~NewsEdit(edit, typed) => let
                val as_sent =
                    edit.turn = 7
                        andalso edit.start = 1
                        andalso edit.finish = 3
                        andalso edit.anchor = 2
                        andalso edit.caret = 4
                val () = buf_push_cstr(b, if as_sent then "edit " else "another edit ")
                val () = buf_push_cstr(b, buf_cstr(typed))
            in
                buf_free(typed)
            end
        | ~NewsTouch(_) => buf_push_cstr(b, "touch")
    ): void
    val () = buf_terminate(b)
in
    b
end

(* The message of this kind, whose text has so many bytes, waits as an event that wants wanted bytes and tells this. *)
fn is_news(kind: int, text_bytes: int, wanted: int, text: Option_vt(Buf), word: string): bool =
    case+ told_with(kind, 0, 0, text_bytes) of
    | ~ToldEvent(e) => let
            val told = news_word(news_of(e, text))
            val same = cstr_same(buf_cstr(told), word)
            val () = buf_free(told)
        in
            is_kind_ev(e.kind, KindSystem()) andalso event_text_bytes(e) = wanted andalso same
        end
    | ~ToldSurface(_) => let
            val () = system_news_free(news_of(event_bare(KindClose()), text))
        in
            false
        end
    | ~ToldSurfaceGone() => let
            val () = system_news_free(news_of(event_bare(KindClose()), text))
        in
            false
        end
    | ~ToldKey(_, _) => let
            val () = system_news_free(news_of(event_bare(KindClose()), text))
        in
            false
        end
    | ~ToldTouch(_) => let
            val () = system_news_free(news_of(event_bare(KindClose()), text))
        in
            false
        end
    | ~ToldRules(_) => let
            val () = system_news_free(news_of(event_bare(KindClose()), text))
        in
            false
        end
    | ~ToldNonsense() => let
            val () = system_news_free(news_of(event_bare(KindClose()), text))
        in
            false
        end

(* No event of the hand has a text to take. *)
fn has_no_text(kind: int): bool =
    case+ told_with(kind, 7, 9, 5) of
    | ~ToldEvent(e) => event_text_bytes(e) = 0
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldKey(_, _) => false
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldNonsense() => false

(* No text is so long: the message is none. *)
fn is_no_text_length(text_bytes: int): bool =
    case+ told_with(11, 0, 0, text_bytes) of
    | ~ToldNonsense() => true
    | ~ToldEvent(_) => false
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldKey(_, _) => false
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false

fn news_wrong(): Nat =
    check("behind the others", is_news(9, 0, 0, no_text(), "rest"))
        + check("in front again", is_news(10, 0, 0, no_text(), "front"))
        + check("a folder", is_news(11, 5, 5, text_of("/a/b"), "folder /a/b"))
        + check("a folder without its text", is_news(11, 0, 0, no_text(), "none"))
        + check("a text below nothing", is_no_text_length(~5))
        + check("a text that was not asked for", is_news(9, 0, 0, text_of("x"), "rest"))
        + check("a finger has no text", has_no_text(3))
        + check("the end has no text", has_no_text(8))

(* ---- Edits ---- *)

(* The five numbers of an edit, then what it types. *)
fn edit_text(
    turn: int,
    start: int,
    finish: int,
    anchor: int,
    caret: int,
    typed: string
): Option_vt(Buf) = let
    val head = bufn_make(EDIT_HEAD_BYTES)
    val () = bufn_set32(head, 0, int_word(turn))
    val () = bufn_set32(head, 1, int_word(start))
    val () = bufn_set32(head, 2, int_word(finish))
    val () = bufn_set32(head, 3, int_word(anchor))
    val () = bufn_set32(head, 4, int_word(caret))
    var whole: Buf = buf_make(64)
    val () = buf_append_range(whole, head, 0, EDIT_HEAD_BYTES)
    val () = bufn_free(head)
    val () = buf_push_cstr(whole, typed)
in
    Some_vt(whole)
end

fn edits_wrong(): Nat =
    check("an edit", is_news(12, 22, 22, edit_text(7, 1, 3, 2, 4, "\303\274"), "edit \303\274"))
        + check(
            "one that only takes away",
            is_news(12, 20, 20, edit_text(7, 1, 3, 2, 4, ""), "edit ")
        )
        + check("an edit without its text", is_news(12, 0, 0, no_text(), "none"))
        + check("half a head", is_news(12, 5, 5, text_of("12345"), "none"))
        + check(
            "a place below nothing",
            is_news(12, 21, 21, edit_text(7, ~1, 3, 2, 4, "a"), "none")
        )
        + check(
            "a place no text has",
            is_news(12, 21, 21, edit_text(7, 1, 3, 2, 0x7FFFFFFF, "a"), "none")
        )
        + check(
            "a showing below nothing",
            is_news(12, 21, 21, edit_text(~7, 1, 3, 2, 4, "a"), "none")
        )

(* ---- Keys ---- *)

(* The key number with what is held, and the character it types: this key, this letter, these bytes. *)
fn is_key(
    number: int,
    c: int,
    key: int,
    letter: int,
    ctrl: bool,
    shift: bool,
    alt: bool,
    bytes: string
): bool =
    case+ told(13, number, c) of
    | ~ToldKey(e, typed) => let
            val text = bufn_make(KEY_TEXT_BYTES)
            val n = typed_text(text, typed)
            var made: Buf = buf_make(8)
            val () = buf_append_range(made, text, 0, n)
            val () = buf_terminate(made)
            val () = bufn_free(text)
            val same = cstr_same(buf_cstr(made), bytes)
            val () = buf_free(made)
        in
            is_kind_ev(e.kind, KindKey())
                andalso e.key = key
                andalso e.letter = letter
                andalso e.mods.ctrl = ctrl
                andalso e.mods.shift = shift
                andalso e.mods.alt = alt
                andalso same
        end
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldEvent(_) => false
    | ~ToldNonsense() => false

fn keys_wrong(): Nat =
    check("a letter", is_key(29, 97, 97, 97, false, false, false, "a"))
        + check("the last letter, large", is_key(54 + 65536, 90, 122, 122, false, true, false, "Z"))
        + check("a digit", is_key(7, 48, 48, 48, false, false, false, "0"))
        + check("select all", is_key(29 + 131072, 0, 97, 97, true, false, false, ""))
        + check("with alt", is_key(21 + 262144, 0, 257, 0, false, false, true, ""))
        + check("all held", is_key(54 + 458752, 0, 122, 122, true, true, true, ""))
        + check(
            "the break of a line types nothing",
            is_key(66, 10, key_code(KeyReturn()), 0, false, false, false, "")
        )
        + check(
            "the backspace",
            is_key(67, 0, key_code(KeyBackspace()), 0, false, false, false, "")
        )
        + check("delete", is_key(112, 0, key_code(KeyDelete()), 0, false, false, false, ""))
        + check("the first F key", is_key(131, 0, 272, 0, false, false, false, ""))
        + check("the last F key", is_key(142, 0, 283, 0, false, false, false, ""))
        + check("a sign by what it types", is_key(56, 46, 46, 0, false, false, false, "."))
        + check("two bytes", is_key(0, 0x15F, 0, 0, false, false, false, "\305\237"))
        + check("three bytes", is_key(0, 0x20AC, 0, 0, false, false, false, "\342\202\254"))
        + check("four bytes", is_key(0, 0x1F600, 0, 0, false, false, false, "\360\237\230\200"))
        + check(
            "the last character",
            is_key(0, 0x10FFFF, 0, 0, false, false, false, "\364\217\277\277")
        )
        + check("past the last character", is_key(0, 0x110000, 0, 0, false, false, false, ""))
        + check("half a pair", is_key(0, 0xD83D, 0, 0, false, false, false, ""))
        + check("a key below nothing", is_nonsense(13, ~1, 97))
        + check("more held than there is", is_nonsense(13, 524288, 97))

(* The clipboard: an event of the kind the desktops have, with its text to take. *)
fn is_paste(text_bytes: int): bool =
    case+ told_with(14, 0, 0, text_bytes) of
    | ~ToldEvent(e) => is_kind_ev(e.kind, KindSelNotify()) andalso event_text_bytes(e) = text_bytes
    | ~ToldKey(_, _) => false
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldNonsense() => false

fn pastes_wrong(): Nat = check("a paste", is_paste(5)) + check("an empty clipboard", is_paste(0))

(* ---- The fingers ---- *)

(* The message tells this touch. *)
fn is_touch(kind: int, x: int, y: int, at: int): bool =
    case+ told_with(kind, x, y, at) of
    | ~ToldTouch(t) => t.x = x andalso t.y = y andalso t.at = at
    | ~ToldRules(_) => false
    | ~ToldEvent(_) => false
    | ~ToldKey(_, _) => false
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldNonsense() => false

fn is_touch_nonsense(kind: int, x: int, y: int, at: int): bool =
    case+ told_with(kind, x, y, at) of
    | ~ToldNonsense() => true
    | ~ToldTouch(_) => false
    | ~ToldRules(_) => false
    | ~ToldEvent(_) => false
    | ~ToldKey(_, _) => false
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false

fn are_rules(slop: int, hold: int, told_slop: int, told_hold: int): bool =
    case+ told(20, slop, hold) of
    | ~ToldRules(rules) => rules.slop = told_slop andalso rules.hold = told_hold
    | ~ToldTouch(_) => false
    | ~ToldEvent(_) => false
    | ~ToldKey(_, _) => false
    | ~ToldSurface(_) => false
    | ~ToldSurfaceGone() => false
    | ~ToldNonsense() => false

(* A gesture is the same behind the ring of events, and takes no text. *)
fn passes(kind: GestureKind, code: int): bool = let
    val event = gesture_event(@{kind = kind, x = ~7, y = 9})
    val text_bytes = event_text_bytes(event)
in
    case+ news_of(event, None_vt()) of
    | ~NewsTouch(g) =>
        g.x = ~7
            andalso g.y = 9
            andalso text_bytes = 0
            andalso event.letter = code
            andalso (gesture_event(g)).letter = code
    | ~NewsNone() => false
    | ~NewsRest() => false
    | ~NewsFront() => false
    | ~NewsBack() => false
    | ~NewsFolder(b) => (buf_free(b); false)
    | ~NewsEdit(_, b) => (buf_free(b); false)
end

fn touches_wrong(): Nat =
    check("a finger comes down", is_touch(15, 10, 20, 1234))
        + check("it moves out of the window", is_touch(16, ~10, ~20, 0))
        + check("it leaves", is_touch(17, 10, 20, 2147483647))
        + check("two of them", is_touch(18, 300, 0, 5))
        + check("a touch taken away", is_touch(19, 0, 0, 5))
        + check("a time below nothing", is_touch_nonsense(15, 1, 2, ~1))
        + check("a place no screen has", is_touch_nonsense(16, 2000000000, 2, 1))
        + check("another one", is_touch_nonsense(16, 2, ~2000000000, 1))
        + check("rules", are_rules(8, 500, 8, 500))
        + check("rules that are none", are_rules(0, ~1, 8, 400))
        + check("a hold", passes(GestureHold(), 2))
        + check("a pull", passes(GesturePull(), 3))
        + check("where it is", passes(GesturePulled(), 4))
        + check("its end", passes(GestureLeft(), 5))
        + check("wider", passes(GestureWider(), 6))
        + check("closer", passes(GestureCloser(), 7))

implement main() = let
    val messages = surfaces_wrong() + events_wrong() + nonsense_wrong() + news_wrong()
    val wrong = messages + edits_wrong() + keys_wrong() + pastes_wrong() + touches_wrong()
    val live = mem_live()
    val () = println!("event=android_message_contracts wrong=", wrong, " live=", live)
in
    if wrong > 0 then 1 else if live = 0 then 0 else 1
end
