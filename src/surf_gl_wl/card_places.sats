(* The places of the window as one look at them saw them (win_wl/wl_surface.sats): which frames the compositor
   still has, and where the next one can go. Pure. *)
staload "win_wl/wl_surface.sats"

(* Place by place, whether the compositor reads the buffer there. *)
typedef PlacesShown = @{
    first = bool,
    second = bool,
    third = bool,
    fourth = bool
}

fun is_shown_state(state: PlaceState):<> bool
fun place_is_shown(shown: PlacesShown, place: FramePlace):<> bool
(* The first place that is open, or ~1. *)
fun place_open(shown: PlacesShown):<> [i:int | ~1 <= i; i < FRAME_PLACES] int(i)
