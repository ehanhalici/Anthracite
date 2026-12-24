(* The scenes of draw_scenes.hats with OpenGL, in the window of the build: each frame is read back from what
   the card drew into and goes to a file of its own, its pixels as the processor's lie in memory. Read by
   verify_cpu_drawing.py. No frame is shown in the window.

   usage: gl_scenes <directory> <generated tables> <source tables> *)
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
staload "os/files.sats"
staload "win/win.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "support/frame_pixels.sats"
staload "gfx_gl/frame_read_airlock.sats"
#include "support/test_window.hats"
#include "support/test_font_files.hats"
#include "gfx/draw_scenes.hats"

(* What the card is called. *)
fn card_told(): void = let
    val name = gl_text(GL_RENDERER)
in
    if stropt_is_some(name) then
        println!("card=", stropt_unsome(name))
    else
        println!("card=unnamed")
end

(* OpenGL tells red, green, blue, alpha; the files hold blue, green, red, alpha. *)
fun row_turned{n:nat | n <= PX_MAX}{i:nat | i <= n} .<n-i>. (
    out: &Buf >> _,
    row: !BufN(4 * n),
    n: int(n),
    i: int(i)
): void =
    if i < n then let
        val at = 4 * i
        val () = buf_push(out, bufn_get(row, at + 2))
        val () = buf_push(out, bufn_get(row, at + 1))
        val () = buf_push(out, bufn_get(row, at))
        val () = buf_push(out, bufn_get(row, at + 3))
    in
        row_turned(out, row, n, i + 1)
    end else
        ()

(* The rows from the top on, of which y are left: OpenGL counts them from below. *)
fun rows_read{w:pos | w <= PX_MAX}{y:nat} .<y>. (
    r: !Rend,
    out: &Buf >> _,
    row: !BufN(4 * w),
    w: int(w),
    y: int(y)
): void =
    if y > 0 then let
        val () = frame_pixels_read(r, 0, y - 1, w, 1, row)
        val () = row_turned(out, row, w, 0)
    in
        rows_read(r, out, row, w, y - 1)
    end else
        ()

fn frame_write(r: !Rend, w: PxPos, h: PxPos, path: string): bool = let
    val row = bufn_make(4 * w)
    var out: Buf = buf_make(4 * w)
    val () = rows_read(r, out, row, w, h)
    val () = bufn_free(row)
    val n = buf_len(out)
    val written = fs_write_buf(path, out, n) = 1
    val () = buf_free(out)
in
    written
end

fun write_from{n:nat | n <= SCENES} .<SCENES-n>. (
    r: !Rend,
    t: !SceneTools,
    w: PxPos,
    h: PxPos,
    directory: string,
    n: int(n)
): void =
    if n < SCENES then let
        val () = scene_draw(r, t, w, h, n)
        var path: Buf = buf_make(1)
        val () = buf_push_cstr(path, directory)
        val () = buf_push_cstr(path, "/")
        val () = buf_push_cstr(path, scene_name(n))
        val () = buf_push_cstr(path, ".gl")
        val written = frame_write(r, w, h, buf_cstr(path))
        val () = buf_free(path)
        val () = scene_told(n)
        val () =
            if written then
                ()
            else
                println!("event=scene_file status=failed")
    in
        write_from(r, t, w, h, directory, n + 1)
    end else
        ()

fn scenes_drawn(p: Plat, r: Rend, directory: string, generated: string, source: string): void = let
    val @(w, h) = platform_dimensions(p)
    val () = println!("window=open w=", w, " h=", h)
    val () = card_told()
    val t = tools_open(r, generated, source)
    val () = write_from(r, t, w, h, directory, 0)
    val () = tools_close(r, t)
in
    test_window_close(p, r)
end

implement main(argc, argv) =
    if argc = 4 then let
        val () = (
            case+ test_window_open() of
            | ~TestWindowNone() => println!("window=none")
            | ~TestWindowOpen(p, r) => scenes_drawn(p, r, argv[1], argv[2], argv[3])
        ): void
    in
        0
    end else
        2
