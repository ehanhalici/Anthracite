(* OpenGL in an X11 window: the visual, the GLX context over the window (win_x11/x11_surface.sats), and
   the renderer that draws in it (gfx/present.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/answers.sats"
staload "win/win.sats"
staload "win_x11/x11_surface.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_gpu/render_open.sats"
staload "gfx_gl/gl_device.sats"
staload "surf_gl_x11/surf_state.sats"
staload "surf_gl_x11/glx.sats"

fn listed_free(list: ptr):<1> void =
    if ptr_isnot_null(list) then
        (* no action: XFree has no outcome to act on *)
        seen_int(int_word(glx_list_free(list)))
    else
        ()

(* The depth a visual answers; one no visual has is logged and answered with the nearest. *)
fn visual_depth{v:int}(v: int(v)):<1> VisualDepth =
    if v < 0 then let
        val () = int_range_rejected{0,VISUAL_DEPTH_MAX}("visual_depth", v)
    in
        0
    end else if v <= 32 then
        v
    else let
        val () = int_range_rejected{0,VISUAL_DEPTH_MAX}("visual_depth", v)
    in
        32
    end

implement surface_choose(dpy, screen) = let
    var fb: ptr = the_null_ptr
    var visual: ptr = the_null_ptr
    var vi: ptr = the_null_ptr
    var list: ptr = the_null_ptr
    var depth: int = 0
    val chose = x_choose_fb(dpy, screen, fb, visual, vi, list, depth)
in
    if chose = 0 then
        SurfaceNoVisual()
    else
        SurfaceChosen(
            GLX_CONFIG(@{fb = fb, vi = vi, list = list}),
            visual,
            visual_depth(int_word(depth))
        )
end

fn no_window():<> ulint = g0int2uint_int_ulint(0)

implement surface_open(dpy, win, config) = let
    val+ ~GLX_CONFIG(c) = config
    val ctx = x_create_ctx(dpy, c.fb)
    val made = x_make_current(dpy, win, ctx)
in
    if ptr_is_null(ctx) then let
        val () = println!("event=platform_open status=rejected reason=gl_context_create_failed")
        val () = listed_free(c.vi)
        val () = listed_free(c.list)
    in
        SurfaceRefused()
    end else if made = 0 then let
        val () = println!("event=platform_open status=rejected reason=gl_make_current_failed")
        val () = x_destroy_ctx(dpy, ctx)
        val () = listed_free(c.vi)
        val () = listed_free(c.list)
    in
        SurfaceRefused()
    end else
        SurfaceReady(GLX_SURFACE(@{ctx = ctx, vi = c.vi, list = c.list}))
end

implement surface_close(dpy, surface) = let
    val+ ~GLX_SURFACE(s) = surface
    (* no action: the context is destroyed next whether or not it was let go *)
    val () = seen_int(int_word(x_make_current(dpy, no_window(), the_null_ptr)))
    val () = x_destroy_ctx(dpy, s.ctx)
    val () = listed_free(s.vi)
in
    listed_free(s.list)
end

(* The context of the window is current since plat_open. *)
implement rend_open(p) =
    case+ gl_device_open() of
    | ~GlReady(dev) => RendReady(render_over(dev))
    | ~GlRefused() => RendRefused(RendNoDevice())

implement rend_present(r, p) = let
    val @(dpy, win) = x11_connection(p)
in
    x_swap(dpy, win)
end
