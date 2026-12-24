(* Drawing with the processor in an X11 window: the window has the default visual of the screen, and the
   rows of a frame that changed go to the server from where they lie (gfx_cpu/frame_out.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "flag.sats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/win.sats"
staload "win_x11/x11_surface.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_cpu/frame_out.sats"
staload "surf_cpu_x11/surf_state.sats"
staload "surf_cpu_x11/cpu_visual.sats"

(* ---- The visual and the surface ---- *)

fn visual_refused(reason: string, visual: DefaultVisual):<1> SurfaceChoice = let
    val () = println!(
        "event=platform_open status=rejected reason=",
        reason,
        " depth=",
        visual.depth,
        " red_mask=",
        visual.red,
        " green_mask=",
        visual.green,
        " blue_mask=",
        visual.blue
    )
in
    SurfaceNoVisual()
end

implement surface_choose(dpy, screen) = let
    val v = x11_default_visual(dpy, screen)
    val depth = v.depth
in
    case+ visual_fit(v.reading, depth, v.red, v.green, v.blue) of
    | VisualFits() => SurfaceChosen(CPU_CONFIG(), v.visual, depth)
    | VisualNotTrueColor() => visual_refused("visual_not_true_color", v)
    | VisualOtherDepth() => visual_refused("visual_depth_not_24_or_32", v)
    | VisualOtherColors() => visual_refused("visual_colors_not_rgb888", v)
end

implement surface_open(dpy, win, config) = let
    val+ ~CPU_CONFIG() = config
in
    SurfaceReady(CPU_SURFACE(Off))
end

implement surface_close(dpy, surface) = let
    val+ ~CPU_SURFACE(_) = surface
in
end

(* ---- The frame ---- *)

implement rend_open(p) = RendReady(render_over())

(* The rows from y on that the window does not show yet go to it, each run of neighbouring ones as one
   image. *)
fun changed_rows_put
    {l:addr}
    {c,w,h,n:int | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; n <= c; 4 * c <= I32_MAX}
    {y:nat | y <= h}
    .<h-y>.
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    p: !Plat,
    frame: Frame(l, w, h),
    y: int(y)
):<1> void = let
    val run = frame_changed(r, y, frame_presented_age(r))
    val first = run.first
    val last = run.last
in
    if first < last then let
        val () = x11_rows_put(size, pixels | p, frame.pixels, frame.w, frame.h, first, last)
    in
        changed_rows_put(size, pixels | r, p, frame, last)
    end else
        ()
end

implement rend_present(r, p) = let
    val () =
        if is_on(x11_exposed_taken(p)) then
            frame_lost(r)
        else
            ()
    val (size, pixels | frame) = frame_lend(r)
    val () = changed_rows_put(size, pixels | r, p, frame, 0)
    val () = frame_presented(r)
    val () = frame_return(pixels | r)
in
    x11_flush(p)
end
