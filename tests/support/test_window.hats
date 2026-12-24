(* The window of a harness that draws: one program, one window. *)
#ifndef ANTHRACITE_TEST_WINDOW_HATS
#define ANTHRACITE_TEST_WINDOW_HATS

staload "win/win.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"

(* The window and the renderer of a harness that draws. *)
datavtype TestWindow =
    | TestWindowOpen of (Plat, Rend)
    (* there is no display to draw on, or the drawing was refused; the backend has logged why *)
    | TestWindowNone

fun test_window_open(): TestWindow =
    case+ plat_open() of
    | ~PlatRefused(_) => TestWindowNone()
    | ~PlatReady(p) =>
        case+ rend_open(p) of
        | ~RendReady(r) => TestWindowOpen(p, r)
        | ~RendRefused(_) => let
                val () = plat_close(p)
            in
                TestWindowNone()
            end

fun test_window_close(p: Plat, r: Rend): void = let
    val () = rend_close(r)
in
    plat_close(p)
end

#endif
