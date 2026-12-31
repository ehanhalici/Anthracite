#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/event_ring.sats"
staload "win/system_news.sats"
staload "win_android/android_message.sats"

(* An event of the pointer at a place; ingress rejects a place out of range. *)
fn pointed{x,y:int}(kind: EvKind, button: ButtonRead, x: int(x), y: int(y)):<1> Told = let
    val event = @{
        kind = kind,
        x = event_px_read(x),
        y = event_px_read(y),
        button = button,
        mods = @{ctrl = false, shift = false, alt = false},
        key = 0,
        letter = 0
    }: WindowEvent
in
    ToldEvent(event)
end

fn surface_of{w,h:int}(w: int(w), h: int(h)):<1> Told =
    if w < 1 then
        ToldNonsense()
    else if h < 1 then
        ToldNonsense()
    else if w > PX_MAX_VALUE then
        ToldNonsense()
    else if h > PX_MAX_VALUE then
        ToldNonsense()
    else
        ToldSurface(w, h)

(* The length of a text is one a text can have: none is empty where one is due. *)
fn system_told{w:pos | w <= 16}{n:int}(what: int(w), n: int(n)):<1> Told =
    if n < 0 then
        ToldNonsense()
    else if n > PX_MAX_VALUE then
        ToldNonsense()
    else let
        val event = @{
            kind = KindSystem(),
            x = what,
            y = n,
            button = ReadNoButton(),
            mods = @{ctrl = false, shift = false, alt = false},
            key = 0,
            letter = 0
        }: WindowEvent
    in
        ToldEvent(event)
    end

implement told_of(message) = let
    val what = bufn_get32(message, 0)
    val x = bufn_get32(message, 1)
    val y = bufn_get32(message, 2)
in
    if what = TOLD_SURFACE then
        surface_of(x, y)
    else if what = TOLD_SURFACE_GONE then
        ToldSurfaceGone()
    else if what = TOLD_MOVE then
        pointed(KindMotion(), ReadNoButton(), x, y)
    else if what = TOLD_DOWN then
        pointed(KindDown(), ReadLeft(), x, y)
    else if what = TOLD_UP then
        pointed(KindUp(), ReadLeft(), x, y)
    else if what = TOLD_WHEEL_UP then
        pointed(KindWheel(), ReadWheelUp(), x, y)
    else if what = TOLD_WHEEL_DOWN then
        pointed(KindWheel(), ReadWheelDown(), x, y)
    else if what = TOLD_CLOSE then
        ToldEvent(event_bare(KindClose()))
    else if what = TOLD_REST then
        system_told(what, 0)
    else if what = TOLD_FRONT then
        system_told(what, 0)
    else if what = TOLD_FOLDER then
        system_told(what, bufn_get32(message, 3))
    else
        ToldNonsense()
end

(* ---- News of the system ---- *)

implement event_text_bytes(event) =
    if is_kind_ev(event.kind, KindSystem()) then let
        val n = event.y
    in
        if n > 0 then n else 0
    end else
        0

fn text_let_go(text: Option_vt(Buf)):<1> void =
    case+ text of
    | ~None_vt() => ()
    | ~Some_vt(b) => buf_free(b)

fn bare_news(what: PxRead):<1> SystemNews =
    if what = TOLD_REST then
        NewsRest()
    else if what = TOLD_FRONT then
        NewsFront()
    else
        NewsNone()

implement news_of(event, text) =
    if event.x = TOLD_FOLDER then (
        case+ text of
        | ~Some_vt(path) => NewsFolder(path)
        | ~None_vt() => NewsNone()
    ) else let
        val () = text_let_go(text)
    in
        bare_news(event.x)
    end
