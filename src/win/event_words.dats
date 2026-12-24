(* The gates of win/event_words.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/event_words.sats"

implement event_px_read(v) =
    if v < ~PX_MAX_VALUE then
        ~16777217
    else if v <= PX_MAX_VALUE then
        v
    else
        ~16777217

implement event_button_read(button) =
    if button = 1 then
        ReadLeft()
    else if button = 2 then
        ReadMiddle()
    else if button = 3 then
        ReadRight()
    else if button = 4 then
        ReadWheelUp()
    else if button = 5 then
        ReadWheelDown()
    else
        ReadNoButton()

implement event_letter_read(c) = if c < 0 then ~1 else if c <= 122 then c else ~1

implement event_key_read(k) = if k < 0 then ~1 else if k <= 283 then k else ~1

implement event_text_count(cap, n) = if n < 0 then ~1 else if n <= cap then n else ~2
