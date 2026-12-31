(* The runner of tests/surf_gl_wl/verify_card_window.py: a Wayland window drawn in with OpenGL, which does what
   the numbers on its standard input ask and tells what came of it in one line. What it shows is read by the
   verifier, which is the compositor, from the buffers it is given.

   usage: card_window_contracts [<generated tables> <source tables>]

   1 k     draws a frame of k rectangles and has it shown; each is five numbers more: x, y, width, height and the
           colour 0xRRGGBB
   2 ms    waits for news and takes the events there are: how many, how many asked for a frame, whether the window
           is to close, and the size of the window then
   3 _     ends
   4 n     draws the scene of that number (gfx/draw_scenes.hats), when the tables were named, reads back what the
           card drew, and has it shown: the scene's name, and the sum of what was read *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "foundation/palette.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "support/frame_pixels.sats"
#include "support/test_window.hats"
#include "support/test_font_files.hats"
#include "gfx/draw_scenes.hats"

#define END 3

(* The next number of the standard input; END when there is none. *)
fn number_read(): I32 = let
    var n: int?
in
    if fileref_load_int(stdin_ref, n) then let
        prval () = opt_unsome(n)
        val v = int_word(n)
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

fn frame_drawn(p: !Plat, r: !Rend, k: I32): void = let
    val @(w, h) = platform_dimensions(p)
    val () = rend_begin(r, w, h)
    val () = if k > 0 then rects_drawn(r, k) else ()
    val () = rend_flush(r)
    val () = test_presented(r, p)
in
    println!("frame w=", w, " h=", h)
end

datavtype Tools =
    | ToolsOpen of SceneTools
    | ToolsNone

(* A sum of colours: the verifier takes the same of the buffer it gets. *)
typedef Sum = natLt(65521)

(* Of the bytes from i on, the red, the green and the blue; the fourth of a pixel says nothing. *)
fun bytes_summed{n:nat | n <= 4 * PX_MAX}{i:nat | i <= n} .<n-i>. (
    b: !BufN(n),
    n: int(n),
    i: int(i),
    sum: Sum
): Sum =
    if i < n then let
        val sum = (
            if i % 4 = 3 then
                sum
            else
                (sum * 31 + bufn_get(b, i)) % 65521
        ): Sum
    in
        bytes_summed(b, n, i + 1, sum)
    end else
        sum

(* Of the rows from the top on, of which y are left: OpenGL counts them from below. *)
fun rows_summed{n:pos | n <= 4 * PX_MAX}{y:nat} .<y>. (
    r: !Rend,
    row: !BufN(n),
    n: int(n),
    w: PxPos,
    y: int(y),
    sum: Sum
): Sum =
    if y > 0 then let
        val () = frame_pixels_read(r, 0, y - 1, w, 1, row)
    in
        rows_summed(r, row, n, w, y - 1, bytes_summed(row, n, 0, sum))
    end else
        sum

fn frame_sum(r: !Rend, w: PxPos, h: PxPos): Sum = let
    val row = bufn_make(4 * w)
    val sum = rows_summed(r, row, 4 * w, w, h, 0)
    val () = buf_free(buf_index_close(row))
in
    sum
end

fn scene_shown(p: !Plat, r: !Rend, tools: !Tools, n: I32): void =
    case+ tools of
    | ToolsNone() => println!("scene=none")
    | @ToolsOpen(t) =>
        if n >= 0 then
            if n < SCENES then let
                val @(w, h) = platform_dimensions(p)
                val () = scene_draw(r, t, w, h, n)
                val sum = frame_sum(r, w, h)
                val () = test_presented(r, p)
                prval () = fold@(tools)
            in
                println!("scene=", scene_name(n), " sum=", sum)
            end else let
                prval () = fold@(tools)
            in
                println!("scene=none")
            end
        else let
            prval () = fold@(tools)
        in
            println!("scene=none")
        end

typedef News = @{
    taken = natLte(1000),
    exposed = natLte(1000),
    closes = bool
}

(* The events there are; the size of the window is what the last one told. *)
fun events_taken{k:nat | k <= 1000}{e:nat | e + k <= 1000} .<k>. (
    p: !Plat,
    left: int(k),
    exposed: int(e),
    closes: bool
): News =
    if left = 0 then
        @{taken = 1000, exposed = exposed, closes = closes}
    else if plat_pending(p) = 0 then
        @{taken = 1000 - left, exposed = exposed, closes = closes}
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
                events_taken(p, left - 1, exposed, closes)
            end
        | KindExpose() => events_taken(p, left - 1, exposed + 1, closes)
        | KindClose() => events_taken(p, left - 1, exposed, true)
        | KindNone() => events_taken(p, left - 1, exposed, closes)
        | KindKey() => events_taken(p, left - 1, exposed, closes)
        | KindDown() => events_taken(p, left - 1, exposed, closes)
        | KindUp() => events_taken(p, left - 1, exposed, closes)
        | KindMotion() => events_taken(p, left - 1, exposed, closes)
        | KindWheel() => events_taken(p, left - 1, exposed, closes)
        | KindSelReq() => events_taken(p, left - 1, exposed, closes)
        | KindSelNotify() => events_taken(p, left - 1, exposed, closes)
        | KindSelClear() => events_taken(p, left - 1, exposed, closes)
        | KindSystem() => events_taken(p, left - 1, exposed, closes)
    end

fn events_told(p: !Plat, ms: I32): void = let
    val () = (
        if ms >= 0 then let
            val _ = plat_wait(p, ms)
        in
        end else
            ()
    ): void
    val news = events_taken(p, 1000, 0, false)
    val @(w, h) = platform_dimensions(p)
in
    println!(
        "events=",
        news.taken,
        " exposed=",
        news.exposed,
        " closes=",
        news.closes,
        " w=",
        w,
        " h=",
        h
    )
end

fun steps{k:nat} .<k>. (p: !Plat, r: !Rend, tools: !Tools, left: int(k)): void =
    if left > 0 then let
        val what = number_read()
        val n = number_read()
        val goes_on = what = 1 orelse what = 2 orelse what = 4
        val () =
            if what = 1 then
                frame_drawn(p, r, n)
            else if what = 2 then
                events_told(p, n)
            else if what = 4 then
                scene_shown(p, r, tools, n)
            else
                ()
        val () = fileref_flush(stdout_ref)
    in
        if goes_on then
            steps(p, r, tools, left - 1)
        else
            ()
    end else
        ()

fn run(p: Plat, r: Rend, tools: Tools): void = let
    val @(w, h) = platform_dimensions(p)
    val () = println!("window=open w=", w, " h=", h)
    val () = fileref_flush(stdout_ref)
    val () = steps(p, r, tools, 1000000)
    val () = (
        case+ tools of
        | ~ToolsNone() => ()
        | ~ToolsOpen(t) => tools_close(r, t)
    ): void
in
    test_window_close(p, r)
end

implement main(argc, argv) = let
    val () = (
        case+ test_window_open() of
        | ~TestWindowNone() => println!("window=none")
        | ~TestWindowOpen(p, r) =>
            if argc = 3 then let
                val t = tools_open(r, argv[1], argv[2])
            in
                run(p, r, ToolsOpen(t))
            end else
                run(p, r, ToolsNone())
    ): void
    val live = mem_live()
    val () = println!("live=", live)
in
    if live = 0 then 0 else 1
end
