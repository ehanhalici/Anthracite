(* The window of a harness that draws: one program, one window. *)
#ifndef ANTHRACITE_TEST_WINDOW_HATS
#define ANTHRACITE_TEST_WINDOW_HATS

staload "foundation/pixel.sats"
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

fun test_shapes_drawn{n:nat} .<n>. (r: !Rend, left: int(n)): void =
    if left > 0 then let
        val () = rend_rect(r, 0, 0, 1, 1, 0xFFu)
        val () = rend_rrect(r, 0, 0, 8, 8, 2, 0xFFu)
    in
        test_shapes_drawn(r, left - 1)
    end else
        ()

(* A renderer keeps room for the longest frame it had. After this one no frame of a test is longer, so what
   is still held when a test ends is what the test left. *)
fun test_long_frame(r: !Rend, w: PxPos, h: PxPos): void = let
    val () = rend_begin(r, w, h)
    val () = test_shapes_drawn(r, 2048)
in
    rend_flush(r)
end

(* The frame is shown; that the renderer goes on with another graphics card is told. *)
fun test_presented(r: !Rend, p: !Plat): void =
    case+ rend_present(r, p) of
    | PresentedWell() => ()
    | PresentedAnew() => println!("presented=anew")

fun test_window_close(p: Plat, r: Rend): void = let
    val () = rend_close(r)
in
    plat_close(p)
end

#endif
