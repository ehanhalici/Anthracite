(* The working out of frame_places.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/frame_out.sats"
staload "win_wl/wl_surface.sats"
staload "surf_cpu_wl/surf_state.sats"
staload "surf_cpu_wl/frame_places.sats"

implement is_worth_more(a, b) =
    if a.age = b.age then
        a.words > b.words
    else
        a.age > b.age

implement words_given(n, had) =
    if had = 0 then
        n
    else
        min(n + n / 4, FRAME_WORDS_MAX)

implement rows_told(parts, n, s, w, y0, y1) =
    if n < FRAME_PARTS then let
        val () = parts.[n] := @{x = 0, y = y0, w = w, h = y1 - y0}
    in
        @(n + 1, y0)
    end else let
        val () = parts.[FRAME_PARTS - 1] := @{x = 0, y = s, w = w, h = y1 - s}
    in
        @(n, s)
    end
