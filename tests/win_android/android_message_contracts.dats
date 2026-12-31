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

fn is_surface(kind: int, x: int, y: int): bool =
    case+ told(kind, x, y) of
    | ~ToldSurface(w, h) => w = x andalso h = y
    | ~ToldSurfaceGone() => false
    | ~ToldEvent(_) => false
    | ~ToldNonsense() => false

fn is_gone(kind: int): bool =
    case+ told(kind, 0, 0) of
    | ~ToldSurfaceGone() => true
    | ~ToldSurface(_, _) => false
    | ~ToldEvent(_) => false
    | ~ToldNonsense() => false

fn is_nonsense(kind: int, x: int, y: int): bool =
    case+ told(kind, x, y) of
    | ~ToldNonsense() => true
    | ~ToldSurface(_, _) => false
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
    | ~ToldSurface(_, _) => false
    | ~ToldSurfaceGone() => false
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
        + check("a kind after the last", is_nonsense(12, 7, 9))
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
        | ~NewsFolder(path) => let
                val () = buf_push_cstr(b, "folder ")
                val () = buf_push_cstr(b, buf_cstr(path))
            in
                buf_free(path)
            end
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
    | ~ToldSurface(_, _) => let
            val () = system_news_free(news_of(event_bare(KindClose()), text))
        in
            false
        end
    | ~ToldSurfaceGone() => let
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
    | ~ToldSurface(_, _) => false
    | ~ToldSurfaceGone() => false
    | ~ToldNonsense() => false

(* No text is so long: the message is none. *)
fn is_no_text_length(text_bytes: int): bool =
    case+ told_with(11, 0, 0, text_bytes) of
    | ~ToldNonsense() => true
    | ~ToldEvent(_) => false
    | ~ToldSurface(_, _) => false
    | ~ToldSurfaceGone() => false

fn news_wrong(): Nat =
    check("behind the others", is_news(9, 0, 0, no_text(), "rest"))
        + check("in front again", is_news(10, 0, 0, no_text(), "front"))
        + check("a folder", is_news(11, 5, 5, text_of("/a/b"), "folder /a/b"))
        + check("a folder without its text", is_news(11, 0, 0, no_text(), "none"))
        + check("a text below nothing", is_no_text_length(~5))
        + check("a text that was not asked for", is_news(9, 0, 0, text_of("x"), "rest"))
        + check("a finger has no text", has_no_text(3))
        + check("the end has no text", has_no_text(8))

implement main() = let
    val wrong = surfaces_wrong() + events_wrong() + nonsense_wrong() + news_wrong()
    val live = mem_live()
    val () = println!("event=android_message_contracts wrong=", wrong, " live=", live)
in
    if wrong > 0 then 1 else if live = 0 then 0 else 1
end
