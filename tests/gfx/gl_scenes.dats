(* The scenes of draw_scenes.hats with OpenGL in an X11 window, one after the other: each is told and
   stays until a number comes on the standard input. Read by verify_cpu_drawing.py.

   usage: gl_scenes <generated tables> <source tables> *)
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
staload "win/win.sats"
staload "win_x11/x11_surface.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
#include "support/test_window.hats"
#include "support/test_font_files.hats"
#include "gfx/draw_scenes.hats"

fn wait_for_word(): void = let
    var n: int?
in
    if fileref_load_int(stdin_ref, n) then let
        prval () = opt_unsome(n)
        prval () = topize(n)
    in
    end else let
        prval () = opt_unnone(n)
    in
    end
end

fun show_from{n:nat | n <= SCENES} .<SCENES-n>. (
    p: !Plat,
    r: !Rend,
    t: !SceneTools,
    n: int(n)
): void =
    if n < SCENES then let
        val @(w, h) = platform_dimensions(p)
        val () = scene_draw(r, t, w, h, n)
        val () = rend_present(r, p)
        val () = scene_told(n)
        val () = fileref_flush(stdout_ref)
        val () = wait_for_word()
    in
        show_from(p, r, t, n + 1)
    end else
        ()

fn scenes_shown(p: Plat, r: Rend, generated: string, source: string): void = let
    val @(_, win) = x11_connection(p)
    val @(w, h) = platform_dimensions(p)
    val () = println!("window=", win, " w=", w, " h=", h)
    val t = tools_open(r, generated, source)
    val () = show_from(p, r, t, 0)
    val () = tools_close(r, t)
in
    test_window_close(p, r)
end

implement main(argc, argv) =
    if argc = 3 then let
        val () = (
            case+ test_window_open() of
            | ~TestWindowNone() => println!("window=none")
            | ~TestWindowOpen(p, r) => scenes_shown(p, r, argv[1], argv[2])
        ): void
    in
        0
    end else
        2
