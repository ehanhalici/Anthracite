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
    else
        ToldNonsense()
end
