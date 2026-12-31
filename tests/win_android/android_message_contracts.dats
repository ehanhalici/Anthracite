(* What the window of Android decides without Android: the messages of its Java side
   (win_android/android_message.sats). It runs on every system. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/event_ring.sats"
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

fn told(kind: int, x: int, y: int): Told = let
    val message = bufn_make(MESSAGE_BYTES)
    val () = bufn_set32(message, 0, int_word(kind))
    val () = bufn_set32(message, 1, int_word(x))
    val () = bufn_set32(message, 2, int_word(y))
    val () = bufn_set32(message, 3, 0)
    val read = told_of(message)
    val () = bufn_free(message)
in
    read
end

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
        + check("a kind after the last", is_nonsense(9, 7, 9))
        + check("a kind below nothing", is_nonsense(~1, 7, 9))

implement main() = let
    val wrong = surfaces_wrong() + events_wrong() + nonsense_wrong()
    val live = mem_live()
    val () = println!("event=android_message_contracts wrong=", wrong, " live=", live)
in
    if wrong > 0 then 1 else if live = 0 then 0 else 1
end
