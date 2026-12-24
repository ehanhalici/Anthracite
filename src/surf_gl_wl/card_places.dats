(* The places of card_places.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "win_wl/wl_surface.sats"
staload "surf_gl_wl/card_places.sats"

implement is_shown_state(state) =
    case+ state of
    | PlaceEmpty() => false
    | PlaceFree() => false
    | PlaceShown() => true

implement place_is_shown(shown, place) =
    if place = 0 then
        shown.first
    else if place = 1 then
        shown.second
    else if place = 2 then
        shown.third
    else
        shown.fourth

implement place_open(shown) =
    if ~shown.first then
        0
    else if ~shown.second then
        1
    else if ~shown.third then
        2
    else if ~shown.fourth then
        3
    else
        ~1
