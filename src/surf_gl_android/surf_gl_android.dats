(* OpenGL ES in an Android window: the EGL context, the surface over the window while there is one
   (win_android/android_surface.sats), and the renderer that draws in it (gfx/present.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "os/process.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_gpu/render_open.sats"
staload "gfx_gl/gl_device.sats"
staload "win_android/native_window.sats"
staload "win_android/android_link.sats"
staload "win_android/android_surface.sats"
staload "win_android/win_state.sats"
staload "surf_gl_android/surf_state.sats"
staload "surf_gl_android/egl_c.sats"

(* ---- The context ---- *)

fn egl_failed(call: string):<1> void =
    println!("event=egl_window status=failed call=", call, " error=", eglGetError())

(* The display's best configuration for a window and for the surface nobody sees, with eight bits of each colour. The
   alpha is not seen: a frame is copied into a texture that has one (gfx_gl/gl_device.dats gpu_capture), which OpenGL ES
   does from a frame with an alpha alone. Null when there is none. *)
fn config_choose{p:agz}{n:int}(held: !EglDisplay(p, n) | display: ptr(p)):<1> ptr = let
    var attributes = @[int] (
        EGL_SURFACE_TYPE,
        g0int_add(EGL_WINDOW_BIT, EGL_PBUFFER_BIT),
        EGL_RENDERABLE_TYPE,
        EGL_OPENGL_ES3_BIT,
        EGL_RED_SIZE,
        8,
        EGL_GREEN_SIZE,
        8,
        EGL_BLUE_SIZE,
        8,
        EGL_ALPHA_SIZE,
        8,
        EGL_NONE
    )
    var config: ptr = the_null_ptr
    var count: int = 0
    val done = eglChooseConfig{p}{n}{6}(held | display, attributes, config, 1, count)
in
    if done > 0u andalso count > 0 then
        config
    else
        the_null_ptr
end

fn context_make{p:agz}{n:int}(
    held: !EglDisplay(p, n) >> EglDisplay(p, m) | display: ptr(p),
    config: ptr
):<1> #[c:agez; m:int | (c > null && m == n + 1) || (c == null && m == n)] (
    option_v(EglContext(c, p), c > null) | ptr(c)
) = let
    var attributes = @[int] (EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE)
in
    eglCreateContext{p}{n}{1}(held | display, config, the_null_ptr, attributes)
end

fn blank_make{p:agz}{n:int}(
    held: !EglDisplay(p, n) >> EglDisplay(p, m) | display: ptr(p),
    config: ptr
):<1> #[e:agez; m:int | (e > null && m == n + 1) || (e == null && m == n)] (
    option_v(EglSurface(e, p, null, false), e > null) | ptr(e)
) = let
    var attributes = @[int] (EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE)
in
    eglCreatePbufferSurface{p}{n}{2}(held | display, config, attributes)
end

(* What follows ends one thing each; the answers say nothing that could be acted on: the thing is gone. *)

fn display_ended{p:agz}(held: EglDisplay(p, 0) | display: ptr(p)):<1> void = let
    (* no action: it is over whatever the answer *)
    val _ = eglTerminate(held | display)
in
end

fn context_ended{p,c:agz}(
    display_held: EglDisplay(p, 1), held: EglContext(c, p) | display: ptr(p),
    context: ptr(c)
):<1> void = let
    (* no action: it is over whatever the answer *)
    val _ = eglDestroyContext(display_held, held | display, context)
in
    display_ended(display_held | display)
end

fn blank_ended{p,c,b:agz}(
    display_held: EglDisplay(p, 2), context_held: EglContext(c, p), held: EglSurface(
        b,
        p,
        null,
        false
    ) | k: Kept(p, c, b)
):<1> void = let
    (* no action: it is over whatever the answer *)
    val _ = eglDestroySurface(display_held, held | k.display, k.blank)
    prval None_v() = held
in
    context_ended(display_held, context_held | k.display, k.context)
end

(* The context draws in the surface nobody sees. *)
fn begun{p,c,b:agz}(
    display_held: EglDisplay(p, 2), context_held: EglContext(c, p), held: EglSurface(
        b,
        p,
        null,
        false
    ) | k: Kept(p, c, b)
):<1> Surface = let
    val done = egl_begin(display_held, context_held, held | k.display, k.blank, k.blank, k.context)
in
    if done > 0u then
        GLES_SURFACE(display_held, context_held, held | k, ScreenNone())
    else let
        val () = egl_failed("eglMakeCurrent")
        val () = blank_ended(display_held, context_held, held | k)
    in
        GLES_GONE()
    end
end

fn over_context{p,c:agz}(
    display_held: EglDisplay(p, 1), context_held: EglContext(c, p) | display: ptr(p),
    context: ptr(c),
    config: ptr,
    anew: bool
):<1> Surface = let
    val (held | blank) = blank_make(display_held | display, config)
in
    if ptr_is_null(blank) then let
        prval None_v() = held
        val () = egl_failed("eglCreatePbufferSurface")
        val () = context_ended(display_held, context_held | display, context)
    in
        GLES_GONE()
    end else let
        prval Some_v(held) = held
    in
        begun(
            display_held, context_held, held | @{
                display = display,
                context = context,
                config = config,
                blank = blank,
                anew = anew,
                troubled = false
            }
        )
    end
end

fn over_display{p:agz}(held: EglDisplay(p, 0) | display: ptr(p), anew: bool):<1> Surface = let
    val config = config_choose(held | display)
in
    if ptr_is_null(config) then let
        val () = egl_failed("eglChooseConfig")
        val () = display_ended(held | display)
    in
        GLES_GONE()
    end else let
        val (context_held | context) = context_make(held | display, config)
    in
        if ptr_is_null(context) then let
            prval None_v() = context_held
            val () = egl_failed("eglCreateContext")
            val () = display_ended(held | display)
        in
            GLES_GONE()
        end else let
            prval Some_v(context_held) = context_held
        in
            over_context(held, context_held | display, context, config, anew)
        end
    end
end

(* A context that draws where nobody sees it, or GLES_GONE (logged). *)
fn context_open(anew: bool):<1> Surface = let
    val display = eglGetDisplay(the_null_ptr)
in
    if ptr_is_null(display) then let
        val () = egl_failed("eglGetDisplay")
    in
        GLES_GONE()
    end else let
        prval held = unit_v()
        val done = eglInitialize(held | display, the_null_ptr, the_null_ptr)
    in
        if done > 0u then let
            prval Some_v(held) = held
        in
            over_display(held | display, anew)
        end else let
            prval None_v() = held
            val () = egl_failed("eglInitialize")
        in
            GLES_GONE()
        end
    end
end

(* ---- The window ---- *)

datavtype WindowLeft =
    | {w:agz} WindowLeft of (WindowHeld(w) | ptr(w))
    | WindowNone of ()

fn window_dropped(left: WindowLeft):<1> void =
    case+ left of
    | ~WindowNone() => ()
    | ~WindowLeft(held | window) => window_release(held | window)

(* Everything ends but the window, which is given back. *)
fn ended(surface: Surface):<1> WindowLeft =
    case+ surface of
    | ~GLES_GONE() => WindowNone()
    | ~GLES_SURFACE(display_held, context_held, blank_held | k, screen) => (
            case+ screen of
            | ~ScreenNone() => let
                    (* no action: it is over whatever the answer *)
                    val _ = egl_end(
                        display_held, blank_held | k.display,
                        the_null_ptr,
                        the_null_ptr,
                        the_null_ptr
                    )
                    val () = blank_ended(display_held, context_held, blank_held | k)
                in
                    WindowNone()
                end
            | ~ScreenOver(held | over, window) => let
                    (* no action: it is over whatever the answer *)
                    val _ = egl_end(
                        display_held, held | k.display,
                        the_null_ptr,
                        the_null_ptr,
                        the_null_ptr
                    )
                    (* no action: it is over whatever the answer *)
                    val _ = eglDestroySurface(display_held, held | k.display, over)
                    prval Some_v(window_held) = held
                    val () = blank_ended(display_held, context_held, blank_held | k)
                in
                    WindowLeft(window_held | window)
                end
        )

implement surface_close(surface) = window_dropped(ended(surface))

datavtype Attached =
    | AttachedTo of Surface
    (* the context does not draw in it *)
    | {w:agz} AttachedNot of (WindowHeld(w) | Surface, ptr(w))

(* The context goes from the surface nobody sees to the one over the window. *)
fn turned{p,c,b,e,w:agz}(
    display_held: EglDisplay(p, 3), context_held: EglContext(c, p), blank_held: EglSurface(
        b,
        p,
        null,
        true
    ), held: EglSurface(e, p, w, false) | k: Kept(p, c, b),
    over: ptr(e),
    window: ptr(w)
):<1> Attached = let
    val done =
        egl_turn_to(display_held, context_held, blank_held, held | k.display, over, over, k.context)
in
    if done > 0u then
        AttachedTo(GLES_SURFACE(
            display_held, context_held, blank_held | k,
            ScreenOver(held | over, window)
        ))
    else let
        val () = egl_failed("eglMakeCurrent")
        (* no action: it is over whatever the answer *)
        val _ = eglDestroySurface(display_held, held | k.display, over)
        prval Some_v(window_held) = held
    in
        AttachedNot(
            window_held | GLES_SURFACE(display_held, context_held, blank_held | k, ScreenNone()),
            window
        )
    end
end

(* Of a surface without a window. *)
fn attached{w:agz}(held: WindowHeld(w) | surface: Surface, window: ptr(w)):<1> Attached =
    case+ surface of
    | ~GLES_GONE() => AttachedNot(held | GLES_GONE(), window)
    | ~GLES_SURFACE(display_held, context_held, blank_held | k, screen) => (
            case+ screen of
            | ~ScreenOver(over_held | over, before) => let
                    val again = GLES_SURFACE(
                        display_held, context_held, blank_held | k,
                        ScreenOver(over_held | over, before)
                    )
                in
                    AttachedNot(held | again, window)
                end
            | ~ScreenNone() => let
                    prval window_held = held
                    val (made | over) = eglCreateWindowSurface(
                        display_held, window_held | k.display,
                        k.config,
                        window,
                        the_null_ptr
                    )
                in
                    if ptr_is_null(over) then let
                        prval None_v() = made
                        prval Some_v(window_held) = window_held
                        val () = egl_failed("eglCreateWindowSurface")
                        val again =
                            GLES_SURFACE(display_held, context_held, blank_held | k, ScreenNone())
                    in
                        AttachedNot(window_held | again, window)
                    end else let
                        prval Some_v(made) = made
                        prval None_v() = window_held
                    in
                        turned(display_held, context_held, blank_held, made | k, over, window)
                    end
                end
        )

(* A context may be lost with the power or a reset of the card: then another draws in the window. *)
fn attached_anew{w:agz}(held: WindowHeld(w) | gone: Surface, window: ptr(w)):<1> Surface = let
    val () = surface_close(gone)
in
    case+ attached(held | context_open(true), window) of
    | ~AttachedTo(surface) => let
            val () = println!("event=egl_context status=renewed")
        in
            surface
        end
    | ~AttachedNot(held | surface, window) => let
            val () = println!("event=egl_context status=gone fallback=no_picture")
            val () = window_release(held | window)
        in
            surface
        end
end

(* The surface without its window, which is released. *)
fn window_left(surface: Surface):<1> Surface =
    case+ surface of
    | ~GLES_GONE() => GLES_GONE()
    | ~GLES_SURFACE(display_held, context_held, blank_held | k, screen) => (
            case+ screen of
            | ~ScreenNone() =>
                GLES_SURFACE(display_held, context_held, blank_held | k, ScreenNone())
            | ~ScreenOver(held | over, window) => let
                    val done = egl_turn_to(
                        display_held, context_held, held, blank_held | k.display,
                        k.blank,
                        k.blank,
                        k.context
                    )
                in
                    if done > 0u then let
                        (* no action: it is over whatever the answer *)
                        val _ = eglDestroySurface(display_held, held | k.display, over)
                        prval Some_v(window_held) = held
                        val () = window_release(window_held | window)
                    in
                        GLES_SURFACE(display_held, context_held, blank_held | k, ScreenNone())
                    end else let
                        val () = egl_failed("eglMakeCurrent")
                        val () = surface_close(GLES_SURFACE(
                            display_held, context_held, blank_held | k,
                            ScreenOver(held | over, window)
                        ))
                    in
                        GLES_GONE()
                    end
                end
        )

implement surface_hidden(surface) = surface := window_left(surface)

implement surface_shown(held | surface, window) =
    case+ attached(held | window_left(surface), window) of
    | ~AttachedTo(shown) => surface := shown
    | ~AttachedNot(held | gone, window) => surface := attached_anew(held | gone, window)

implement surface_open(held | window) =
    case+ attached(held | context_open(false), window) of
    | ~AttachedTo(surface) => SurfaceReady(surface)
    | ~AttachedNot(held | surface, window) => let
            val () = surface_close(surface)
            val () = window_release(held | window)
        in
            SurfaceRefused()
        end

(* ---- The renderer ---- *)

(* The context is current since plat_open. *)
implement rend_open(p) =
    case+ gl_device_open() of
    | ~GlReady(dev) => RendReady(render_over(dev))
    | ~GlRefused() => RendRefused(RendNoDevice())

datatype Shown =
    | ShownWell
    (* there is no window *)
    | ShownUnseen
    (* the renderer's textures were of a context that is gone *)
    | ShownElsewhere
    | ShownLost

fn frame_shown(surface: !Surface):<1> Shown =
    case+ surface of
    | GLES_GONE() => ShownUnseen()
    | @GLES_SURFACE(display_held, _, _ | k, screen) => let
            val shown = (
                case+ screen of
                | ScreenNone() => ShownUnseen()
                | @ScreenOver(held | over, _) =>
                    if k.anew then let
                        prval () = fold@(screen)
                    in
                        ShownElsewhere()
                    end else let
                        val done = eglSwapBuffers(display_held, held | k.display, over)
                        prval () = fold@(screen)
                    in
                        if done > 0u then let
                            val () = k.troubled := false
                        in
                            ShownWell()
                        end else if eglGetError() = EGL_CONTEXT_LOST then
                            ShownLost()
                        else let
                            val () =
                                if k.troubled then
                                    ()
                                else
                                    println!("event=egl_window status=failed call=eglSwapBuffers")
                            val () = k.troubled := true
                        in
                            ShownUnseen()
                        end
                    end
            ): Shown
        in
            fold@(surface);
            shown
        end

(* The time of a frame. *)
macdef FRAME_MICROSECONDS = 16000

(* A frame that nobody sees does not wait for the screen: the program, which draws the next one as soon as this one is
   shown while there is something moving, waits here instead. *)
fn frame_waited():<1> void = let
    (* one that was cut short is as good *)
    val () = seen_int(pause_microseconds(FRAME_MICROSECONDS))
in
end

(* The renderer is over the context there is from now on. *)
fn renderer_followed(surface: !Surface):<1> void =
    case+ surface of
    | GLES_GONE() => ()
    | @GLES_SURFACE(_, _, _ | k, _) => let
            val () = k.anew := false
        in
            fold@(surface)
        end

fn device_anew(gone: GlDevice, surface: &Surface >> _): GlDevice = let
    val () = renderer_followed(surface)
in
    gl_device_anew(gone)
end

fn renderer_anew(r: !Rend, p: !Plat):<1> Presented = let
    val+ @ANDROID_WIN(w) = p
    val () = render_device_change{Surface}(r, device_anew, w.surface)
    val () = fold@(p)
in
    PresentedAnew()
end

(* The same window gets a surface of another context. *)
fn surface_anew(surface: Surface):<1> Surface =
    case+ ended(surface) of
    | ~WindowNone() => GLES_GONE()
    | ~WindowLeft(held | window) => attached_anew(held | GLES_GONE(), window)

implement rend_present(r, p) = let
    val+ @ANDROID_WIN(w) = p
    val shown = frame_shown(w.surface)
    val () =
        case+ shown of
        | ShownLost() => w.surface := surface_anew(w.surface)
        | ShownWell() => ()
        | ShownUnseen() => ()
        | ShownElsewhere() => ()
    val () = fold@(p)
in
    case+ shown of
    | ShownWell() => PresentedWell()
    | ShownUnseen() => let
            val () = frame_waited()
        in
            PresentedWell()
        end
    | ShownElsewhere() => renderer_anew(r, p)
    | ShownLost() => let
            (* the next frame finds the renderer over a context that is gone *)
            val () = frame_waited()
        in
            PresentedWell()
        end
end
