%{#
#include <EGL/egl.h>
#include <EGL/eglext.h>
%}

(* The OpenGL context and the surfaces it draws in, by the calls of EGL 1.5 as they answer: the units of
   surf_gl_wl alone import this face. What is behind each right is told in surf_gl_wl/surf_state.sats. *)
staload "surf_gl_wl/gbm.sats"
staload "surf_gl_wl/surf_state.sats"

(* What a call answers that did it, or did not (0). *)
typedef EglDone = [r:nat] uint(r)

(* ---- The display ---- *)

macdef EGL_PLATFORM_GBM = $extval(uint, "EGL_PLATFORM_GBM_KHR")
macdef EGL_OPENGL_API = $extval(uint, "EGL_OPENGL_API")

(* The display over a device, or null when no driver takes it. *)
fun eglGetPlatformDisplay{l:agz}{d,n:int}(
    held: !GbmDevice(l, d, n) >> GbmDevice(l, d, m) | platform: uint,
    device: ptr(l),
    attributes: ptr(null)
):<!wrt> #[p:agez; m:int | is_made(p,n,m)] (
    option_v(EglDisplay(p, l, 0), p > null) | ptr(p)
) = "mac#"
fun eglInitialize{p,l:agz}{n:int}(
    held: !EglDisplay(p, l, n) | display: ptr(p),
    major: ptr(null),
    minor: ptr(null)
):<!wrt> EglDone = "mac#"
(* The display is of no more use whatever the answer. *)
fun eglTerminate{p,l:agz}{d,n:int}(
    device: !GbmDevice(l, d, n) >> GbmDevice(l, d, n - 1), held: EglDisplay(p, l, 0) |
    display: ptr(p)
):<!wrt> EglDone = "mac#"
(* The contexts made from now on are of that interface. *)
fun eglBindAPI(api: uint):<!wrt> EglDone = "mac#"

(* ---- The configuration ---- *)

macdef EGL_NONE = $extval(int, "EGL_NONE")
macdef EGL_SURFACE_TYPE = $extval(int, "EGL_SURFACE_TYPE")
macdef EGL_WINDOW_BIT = $extval(int, "EGL_WINDOW_BIT")
macdef EGL_RENDERABLE_TYPE = $extval(int, "EGL_RENDERABLE_TYPE")
macdef EGL_OPENGL_BIT = $extval(int, "EGL_OPENGL_BIT")
macdef EGL_RED_SIZE = $extval(int, "EGL_RED_SIZE")
macdef EGL_GREEN_SIZE = $extval(int, "EGL_GREEN_SIZE")
macdef EGL_BLUE_SIZE = $extval(int, "EGL_BLUE_SIZE")
(* Of a display over GBM this is the format of the surfaces the configuration is for. *)
macdef EGL_NATIVE_VISUAL_ID = $extval(int, "EGL_NATIVE_VISUAL_ID")

(* How many configurations are looked at. *)
stadef CONFIGS_MAX = 256

macdef CONFIGS_MAX = 256

(* The first ones that have what is asked, as many as there are and as size says; how many goes to count.
   attributes holds k pairs of a name and its value, and EGL_NONE after them. *)
fun eglChooseConfig{p,l:agz}{n:int}{k:nat}(
    held: !EglDisplay(p, l, n) | display: ptr(p),
    attributes: &(@[int][2 * k + 1]),
    configs: &(@[ptr][CONFIGS_MAX]) >> _,
    size: int(CONFIGS_MAX),
    count: &int >> _
):<!wrt> EglDone = "mac#"
(* The value is written only when the answer is not 0. *)
fun eglGetConfigAttrib{p,l:agz}{n:int}(
    held: !EglDisplay(p, l, n) | display: ptr(p),
    config: ptr,
    attribute: int,
    value: &int >> _
):<!wrt> EglDone = "mac#"

(* ---- The context ---- *)

macdef EGL_CONTEXT_MAJOR_VERSION = $extval(int, "EGL_CONTEXT_MAJOR_VERSION")
macdef EGL_CONTEXT_MINOR_VERSION = $extval(int, "EGL_CONTEXT_MINOR_VERSION")
macdef EGL_CONTEXT_OPENGL_PROFILE_MASK = $extval(int, "EGL_CONTEXT_OPENGL_PROFILE_MASK")
macdef EGL_CONTEXT_OPENGL_CORE_PROFILE_BIT = $extval(int, "EGL_CONTEXT_OPENGL_CORE_PROFILE_BIT")

(* A context that shares nothing with another, or null. *)
fun eglCreateContext{p,l:agz}{n:int}{k:nat}(
    held: !EglDisplay(p, l, n) >> EglDisplay(p, l, m) | display: ptr(p),
    config: ptr,
    share: ptr(null),
    attributes: &(@[int][2 * k + 1])
):<!wrt> #[c:agez; m:int | is_made(c,n,m)] (
    option_v(EglContext(c, p, false), c > null) | ptr(c)
) = "mac#"
fun eglDestroyContext{p,l,c:agz}{n:int}(
    display_held: !EglDisplay(p, l, n) >> EglDisplay(p, l, n - 1), held: EglContext(c, p, false) |
    display: ptr(p),
    context: ptr(c)
):<!wrt> EglDone = "mac#"

(* ---- Surfaces ---- *)

(* A surface that draws into the buffers of the one at window, or null. *)
fun eglCreatePlatformWindowSurface{p,l,s:agz}{n:int}(
    held: !EglDisplay(p, l, n) >> EglDisplay(p, l, m), surface: !GbmSurface(
        s,
        l,
        0,
        false
    ) >> GbmSurface(s, l, 0, e > null) | display: ptr(p),
    config: ptr,
    window: ptr(s),
    attributes: ptr(null)
):<!wrt> #[e:agez; m:int | is_made(e,n,m)] (
    option_v(EglSurface(e, s, p, false), e > null) | ptr(e)
) = "mac#"
(* Not while it is current: it would go only later, and with it what is under it. Not while a buffer is
   locked: they are the EGL surface's in Mesa, and go with it. *)
fun eglDestroySurface{p,l,s,e:agz}{n:int}(
    display_held: !EglDisplay(p, l, n) >> EglDisplay(p, l, n - 1), surface: !GbmSurface(
        s,
        l,
        0,
        true
    ) >> GbmSurface(s, l, 0, false), held: EglSurface(e, s, p, false) | display: ptr(p),
    drawing: ptr(e)
):<!wrt> EglDone = "mac#"

(* The context begins to draw, in that surface; it does not when the answer is 0. *)
fun egl_begin{p,l,c,s,e:agz}{n:int}(
    display_held: !EglDisplay(p, l, n), held: !EglContext(c, p, false) >> EglContext(c, p, r > 0),
    drawing: !EglSurface(e, s, p, false) >> EglSurface(e, s, p, r > 0) | display: ptr(p),
    draw: ptr(e),
    read: ptr(e),
    context: ptr(c)
):<!wrt> #[r:nat] uint(r) = "mac#eglMakeCurrent"
(* It draws in that surface from now on and no more in the one before; when the answer is 0 nothing changed. *)
fun egl_turn_to{p,l,c,s1,e1,s2,e2:agz}{n:int}(
    display_held: !EglDisplay(p, l, n), held: !EglContext(c, p, true), before: !EglSurface(
        e1,
        s1,
        p,
        true
    ) >> EglSurface(e1, s1, p, r == 0), drawing: !EglSurface(e2, s2, p, false) >> EglSurface(
        e2,
        s2,
        p,
        r > 0
    ) | display: ptr(p),
    draw: ptr(e2),
    read: ptr(e2),
    context: ptr(c)
):<!wrt> #[r:nat] uint(r) = "mac#eglMakeCurrent"
(* It draws in none. EGL 1.5, 3.7.3 has no error for this with a display that is there and surfaces that
   are: the answer says nothing. *)
fun egl_end{p,l,c,s,e:agz}{n:int}(
    display_held: !EglDisplay(p, l, n), held: !EglContext(c, p, true) >> EglContext(c, p, false),
    drawing: !EglSurface(e, s, p, true) >> EglSurface(e, s, p, false) | display: ptr(p),
    draw: ptr(null),
    read: ptr(null),
    context: ptr(null)
):<!wrt> EglDone = "mac#eglMakeCurrent"

(* The frame that was drawn is given to the surface under it; when the answer is 0 it was not. *)
fun eglSwapBuffers{p,l,s,e:agz}{n:int}(
    display_held: !EglDisplay(p, l, n), held: !EglSurface(e, s, p, true),
    frame: !BufferFree(s) >> option_v(FrameGiven(s), r > 0) | display: ptr(p),
    drawing: ptr(e)
):<!wrt> #[r:nat] uint(r) = "mac#"
