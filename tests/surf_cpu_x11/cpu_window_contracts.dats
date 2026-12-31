(* The runner of tests/surf_cpu_x11/verify_cpu_window.py: a window drawn in by the processor, which does
   what the numbers on its standard input ask and tells what came of it in one line. The verifier reads the
   window from the X server and what this program sends to it from the connection.

   1 k     draws a frame of k rectangles and shows it; each is five numbers more: x, y, width, height and
           the colour 0xRRGGBB. The line comes when the server has done all it was asked.
   2 ms    waits for news and takes the events there are: how many, and the size of the window then
   3 _     ends *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_x11/x11_surface.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
#include "support/test_window.hats"

#define END 3

(* The next number of the standard input; END when there is none. *)
fn number_read(): Int = let
    var n: int?
in
    if fileref_load_int(stdin_ref, n) then let
        prval () = opt_unsome(n)
        val v = airlock_int(n)
        prval () = topize(n)
    in
        v
    end else let
        prval () = opt_unnone(n)
    in
        END
    end
end

(* A place or an extent of a rectangle: the verifier writes none outside the range. *)
fn side_read(): natLte(100000) = let
    val v = number_read()
in
    if v < 0 then
        0
    else if v > 100000 then
        100000
    else
        v
end

fun rects_drawn{k:nat} .<k>. (r: !Rend, left: int(k)): void =
    if left > 0 then let
        val x = side_read()
        val y = side_read()
        val w = side_read()
        val h = side_read()
        val color = (g0int2uint_int_uint(number_read()) << 8) lor 0xFFu
        val () = rend_rect(r, x, y, w, h, color)
    in
        rects_drawn(r, left - 1)
    end else
        ()

fn frame_shown(p: !Plat, r: !Rend, k: Int): void = let
    val @(w, h) = platform_dimensions(p)
    val () = rend_begin(r, w, h)
    val () = if k > 0 then rects_drawn(r, k) else ()
    val () = rend_flush(r)
    val () = test_presented(r, p)
    (* a question: its answer comes after everything before it is done *)
    val owned = plat_owns(p, SelPrimary())
in
    println!("frame w=", w, " h=", h, " owned=", owned)
end

(* The events there are, at most left of them; the size of the window is what the last one told. *)
fun events_taken{k:nat} .<k>. (p: !Plat, left: int(k), taken: Nat, exposed: Nat): @(Nat, Nat) =
    if left = 0 then
        @(taken, exposed)
    else if plat_pending(p) = 0 then
        @(taken, exposed)
    else let
        val ev = plat_next(p)
    in
        case+ ev.kind of
        | KindResize() => let
                val w = ev.x
                val h = ev.y
                val () =
                    if w > 0 then
                        if h > 0 then plat_set_wh(p, w, h) else ()
                    else
                        ()
            in
                events_taken(p, left - 1, taken + 1, exposed)
            end
        | KindExpose() => events_taken(p, left - 1, taken + 1, exposed + 1)
        | KindNone() => events_taken(p, left - 1, taken + 1, exposed)
        | KindClose() => events_taken(p, left - 1, taken + 1, exposed)
        | KindKey() => events_taken(p, left - 1, taken + 1, exposed)
        | KindDown() => events_taken(p, left - 1, taken + 1, exposed)
        | KindUp() => events_taken(p, left - 1, taken + 1, exposed)
        | KindMotion() => events_taken(p, left - 1, taken + 1, exposed)
        | KindWheel() => events_taken(p, left - 1, taken + 1, exposed)
        | KindSelReq() => events_taken(p, left - 1, taken + 1, exposed)
        | KindSelNotify() => events_taken(p, left - 1, taken + 1, exposed)
        | KindSelClear() => events_taken(p, left - 1, taken + 1, exposed)
        | KindSystem() => events_taken(p, left - 1, taken + 1, exposed)
    end

fn events_told(p: !Plat, ms: Int): void = let
    val _ = (if ms >= ~1 then plat_wait(p, ms) else 0): Int
    val @(taken, exposed) = events_taken(p, 1000, 0, 0)
    val @(w, h) = platform_dimensions(p)
in
    println!("events=", taken, " exposed=", exposed, " w=", w, " h=", h)
end

fun steps{k:nat} .<k>. (p: !Plat, r: !Rend, left: int(k)): void =
    if left = 0 then
        ()
    else let
        val what = number_read()
        val n = number_read()
    in
        if what = 1 then let
            val () = frame_shown(p, r, n)
            val () = fileref_flush(stdout_ref)
        in
            steps(p, r, left - 1)
        end else if what = 2 then let
            val () = events_told(p, n)
            val () = fileref_flush(stdout_ref)
        in
            steps(p, r, left - 1)
        end else
            ()
    end

fn run(p: Plat, r: Rend): void = let
    val @(_, win) = x11_connection(p)
    val @(w, h) = platform_dimensions(p)
    val () = println!("window=", win, " w=", w, " h=", h)
    val () = fileref_flush(stdout_ref)
    val () = steps(p, r, 1000000)
in
    test_window_close(p, r)
end

implement main() = let
    val () = (
        case+ test_window_open() of
        | ~TestWindowOpen(p, r) => run(p, r)
        | ~TestWindowNone() => println!("window=none")
    ): void
    val live = mem_live()
    val () = println!("live=", live)
in
    if live = 0 then 0 else 1
end
