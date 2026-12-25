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

(* The first of the server's configurations that can be drawn in through a window with two buffers and
   eight bits of each colour; null when it has none. *)
fn config_choose{s:int}(dpy: ptr, screen: int(s)):<1> ptr = let
    var attributes = @[int] (
        GLX_X_RENDERABLE,
        True,
        GLX_DRAWABLE_TYPE,
        GLX_WINDOW_BIT,
        GLX_RENDER_TYPE,
        GLX_RGBA_BIT,
        GLX_X_VISUAL_TYPE,
        GLX_TRUE_COLOR,
        GLX_RED_SIZE,
        8,
        GLX_GREEN_SIZE,
        8,
        GLX_BLUE_SIZE,
        8,
        GLX_ALPHA_SIZE,
        8,
        GLX_DEPTH_SIZE,
        0,
        GLX_DOUBLEBUFFER,
        True,
        None
    )
    var count: int
    val (first | list) = glXChooseFBConfig{10}(dpy, screen, attributes, count)
in
    if ptr_is_null(list) then let
        prval None_v() = first
    in
        the_null_ptr
    end else if count <= 0 then let
        prval None_v() = first
    in
        the_null_ptr
    end else let
        prval Some_v(first) = first
        val config = !list
        (* no action: XFree has no outcome to act on *)
        val () = seen_int(int_word(glx_list_free(first | list)))
    in
        config
    end
end

(* The window is made with the visual itself, the server's own: what described it is freed here. *)
fn visual_chosen(config: ptr, info: &VisualInfo):<1> SurfaceChoice =
    SurfaceChosen(GLX_CONFIG(config), info.visual, visual_depth(info.depth))

implement surface_choose(dpy, screen) = let
    val config = config_choose(dpy, screen)
in
    if ptr_is_null(config) then
        SurfaceNoVisual()
    else let
        val (info | list) = glXGetVisualFromFBConfig(dpy, config)
    in
        if ptr_is_null(list) then let
            prval None_v() = info
        in
            SurfaceNoVisual()
        end else let
            prval Some_v(info) = info
            val chosen = visual_chosen(config, !list)
            (* no action: XFree has no outcome to act on *)
            val () = seen_int(int_word(glx_list_free(info | list)))
        in
            chosen
        end
    end
end

datavtype ContextOpening =
    | {l:agz} ContextReady of (GlxContext(l) | ptr(l))
    (* the library or the server makes no such context *)
    | ContextRefused of ()

(* A context of the OpenGL 3.3 core profile over config. *)
fn context_open(dpy: ptr, config: ptr):<1> ContextOpening = let
    val create = glXGetProcAddressARB("glXCreateContextAttribsARB")
in
    if ptr_is_null(create) then
        ContextRefused()
    else let
        var attributes = @[int] (
            GLX_CONTEXT_MAJOR_VERSION,
            3,
            GLX_CONTEXT_MINOR_VERSION,
            3,
            GLX_CONTEXT_PROFILE_MASK,
            GLX_CONTEXT_CORE_PROFILE_BIT,
            None
        )
        val (held | context) =
            glx_context_create{..}{3}(create, dpy, config, the_null_ptr, True, attributes)
    in
        if ptr_is_null(context) then let
            prval None_v() = held
        in
            ContextRefused()
        end else let
            prval Some_v(held) = held
        in
            ContextReady(held | context)
        end
    end
end

(* The context becomes the current one, for good. *)
fn surface_over{l:agz}(
    held: GlxContext(l) | dpy: ptr,
    win: ulint,
    context: ptr(l)
):<1> SurfaceOpening =
    if int_word(glXMakeCurrent(held | dpy, win, context)) = 0 then let
        val () = println!("event=platform_open status=rejected reason=gl_make_current_failed")
        val () = glXDestroyContext(held | dpy, context)
    in
        SurfaceRefused()
    end else
        SurfaceReady(GLX_SURFACE(held | context))

implement surface_open(dpy, win, config) = let
    val+ ~GLX_CONFIG(config) = config
in
    case+ context_open(dpy, config) of
    | ~ContextReady(held | context) => surface_over(held | dpy, win, context)
    | ~ContextRefused() => let
            val () = println!("event=platform_open status=rejected reason=gl_context_create_failed")
        in
            SurfaceRefused()
        end
end

implement surface_close(dpy, surface) = let
    val+ ~GLX_SURFACE(held | context) = surface
    (* no action: the context is destroyed next whether or not it was let go *)
    val () = seen_int(int_word(glx_let_go(dpy, NO_WINDOW, the_null_ptr)))
in
    glXDestroyContext(held | dpy, context)
end

(* Every frame is shown whole. *)
implement surface_exposed(surface) = ()

(* The context of the window is current since plat_open. *)
implement rend_open(p) =
    case+ gl_device_open() of
    | ~GlReady(dev) => RendReady(render_over(dev))
    | ~GlRefused() => RendRefused(RendNoDevice())

implement rend_present(r, p) = let
    val @(dpy, win) = x11_connection(p)
    val () = glXSwapBuffers(dpy, win)
in
    PresentedWell()
end
