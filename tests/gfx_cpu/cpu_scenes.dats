(* The scenes of draw_scenes.hats with the processor, no window: each frame of the asked size goes to a
   file of its own, its pixels as they lie in memory. Read by verify_cpu_drawing.py.

   usage: cpu_scenes <width> <height> <directory> <generated tables> <source tables> *)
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
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/frame_out.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
#include "support/test_font_files.hats"
#include "gfx/draw_scenes.hats"

fun pixels_packed{c,m:nat}{n:nat | n <= c; 4 * n <= m; n <= PIXELS_MAX}{i:nat | i <= n} .<n-i>. (
    pixels: &(@[Pixel][c]),
    b: !BufN(m),
    n: int(n),
    i: int(i)
): void =
    if i < n then let
        val p = array_get_at_gint<Pixel>(pixels, i)
        val () = bufn_set32(b, i, int_word(g0uint2int_uint_int(p)))
    in
        pixels_packed(pixels, b, n, i + 1)
    end else
        ()

fn frame_write(r: !Rend, path: string): bool = let
    val (size, pixels | frame) = frame_lend(r)
    val p = frame.pixels
    val (_ | n) = frame_row(size | frame.h, frame.w)
    val b = bufn_make(4 * n + 4)
    val () = pixels_packed(!p, b, n, 0)
    val () = bufn_set_len(b, 4 * n)
    val b = buf_index_close(b)
    val written = fs_write_buf(path, b, 4 * n) = 1
    val () = buf_free(b)
    val () = frame_return(pixels | r)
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
        val written = frame_write(r, buf_cstr(path))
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

fn side(text: string): PxPos = let
    val v = int_word(g0string2int_int(text))
in
    if v < 1 then
        1
    else if v > 16384 then
        16384
    else
        v
end

implement main(argc, argv) =
    if argc = 6 then let
        val r = render_over()
        val t = tools_open(r, argv[4], argv[5])
        val () = write_from(r, t, side(argv[1]), side(argv[2]), argv[3], 0)
        val () = tools_close(r, t)
        val () = rend_close(r)
        val () = println!("kept=", mem_live())
    in
        0
    end else
        2
