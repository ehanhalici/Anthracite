%{#
#include <EGL/egl.h>
%}

(* The context of OpenGL ES 3.0 and the surfaces it draws in, by the calls of EGL 1.4 as they answer:
   surf_gl_android/surf_gl_android.dats alone imports this face. What is behind each right is told in
   surf_gl_android/surf_state.sats. *)
staload "surf_gl_android/surf_state.sats"
staload "win_android/native_window.sats"

(* What a call answers that did it, or did not (0). *)
typedef EglDone = [r:nat] uint(r)

(* Why the last call failed. *)
fun eglGetError():<!wrt> int = "mac#"

macdef EGL_CONTEXT_LOST = $extval(int, "EGL_CONTEXT_LOST")

(* ---- The display ---- *)

(* The display of the device, at the_null_ptr; null when there is none. *)
fun eglGetDisplay(which: ptr(null)):<!wrt> [p:agez] ptr(p) = "mac#"
fun eglInitialize{p:agz}(
    held: !unit_v >> option_v(EglDisplay(p, 0), r > 0) | display: ptr(p),
    major: ptr(null),
    minor: ptr(null)
):<!wrt> #[r:nat] uint(r) = "mac#"
(* The display counts its beginnings: that of the interface of Android stays. *)
fun eglTerminate{p:agz}(held: EglDisplay(p, 0) | display: ptr(p)):<!wrt> EglDone = "mac#"

(* ---- The configuration ---- *)

macdef EGL_NONE = $extval(int, "EGL_NONE")
macdef EGL_SURFACE_TYPE = $extval(int, "EGL_SURFACE_TYPE")
macdef EGL_WINDOW_BIT = $extval(int, "EGL_WINDOW_BIT")
macdef EGL_PBUFFER_BIT = $extval(int, "EGL_PBUFFER_BIT")
macdef EGL_RENDERABLE_TYPE = $extval(int, "EGL_RENDERABLE_TYPE")
macdef EGL_OPENGL_ES3_BIT = $extval(int, "EGL_OPENGL_ES3_BIT")
macdef EGL_RED_SIZE = $extval(int, "EGL_RED_SIZE")
macdef EGL_GREEN_SIZE = $extval(int, "EGL_GREEN_SIZE")
macdef EGL_BLUE_SIZE = $extval(int, "EGL_BLUE_SIZE")
macdef EGL_ALPHA_SIZE = $extval(int, "EGL_ALPHA_SIZE")

(* The best one that has what is asked goes to config, and how many were written, 1 at most, to count. attributes holds
   k pairs of a name and its value, and EGL_NONE after them. *)
fun eglChooseConfig{p:agz}{n:int}{k:nat}(
    held: !EglDisplay(p, n) | display: ptr(p),
    attributes: &(@[int][2 * k + 1]),
    config: &ptr >> _,
    size: int(1),
    count: &int >> _
):<!wrt> EglDone = "mac#"

(* ---- The context ---- *)

macdef EGL_CONTEXT_CLIENT_VERSION = $extval(int, "EGL_CONTEXT_CLIENT_VERSION")

(* A context that shares nothing with another, or null. *)
fun eglCreateContext{p:agz}{n:int}{k:nat}(
    display_held: !EglDisplay(p, n) >> EglDisplay(p, m) | display: ptr(p),
    config: ptr,
    share: ptr(null),
    attributes: &(@[int][2 * k + 1])
):<!wrt> #[c:agez; m:int | (c > null && m == n + 1) || (c == null && m == n)] (
    option_v(EglContext(c, p), c > null) | ptr(c)
) = "mac#"
fun eglDestroyContext{p,c:agz}{n:int}(
    display_held: !EglDisplay(p, n) >> EglDisplay(p, n - 1), held: EglContext(c, p) |
    display: ptr(p),
    context: ptr(c)
):<!wrt> EglDone = "mac#"

(* ---- Surfaces ---- *)

macdef EGL_WIDTH = $extval(int, "EGL_WIDTH")
macdef EGL_HEIGHT = $extval(int, "EGL_HEIGHT")

(* A surface nobody sees, or null. *)
fun eglCreatePbufferSurface{p:agz}{n:int}{k:nat}(
    display_held: !EglDisplay(p, n) >> EglDisplay(p, m) | display: ptr(p),
    config: ptr,
    attributes: &(@[int][2 * k + 1])
):<!wrt> #[e:agez; m:int | (e > null && m == n + 1) || (e == null && m == n)] (
    option_v(EglSurface(e, p, null, false), e > null) | ptr(e)
) = "mac#"
(* A surface that draws into the window, or null; the window belongs to it until it is destroyed. *)
fun eglCreateWindowSurface{p,w:agz}{n:int}(
    display_held: !EglDisplay(p, n) >> EglDisplay(p, m), window_held: !WindowHeld(w) >> option_v(
        WindowHeld(w),
        e == null
    ) | display: ptr(p),
    config: ptr,
    window: ptr(w),
    attributes: ptr(null)
):<!wrt> #[e:agez; m:int | (e > null && m == n + 1) || (e == null && m == n)] (
    option_v(EglSurface(e, p, w, false), e > null) | ptr(e)
) = "mac#"
(* Not while it is current: it would go only later. *)
fun eglDestroySurface{p,e:agz}{w:addr}{n:int}(
    display_held: !EglDisplay(p, n) >> EglDisplay(p, n - 1), held: !EglSurface(
        e,
        p,
        w,
        false
    ) >> option_v(WindowHeld(w), w > null) | display: ptr(p),
    surface: ptr(e)
):<!wrt> EglDone = "mac#"

(* The context begins to draw, in that surface; it does not when the answer is 0. *)
fun egl_begin{p,c,e:agz}{w:addr}{n:int}(
    display_held: !EglDisplay(p, n), held: !EglContext(c, p), surface: !EglSurface(
        e,
        p,
        w,
        false
    ) >> EglSurface(e, p, w, r > 0) | display: ptr(p),
    draw: ptr(e),
    read: ptr(e),
    context: ptr(c)
):<!wrt> #[r:nat] uint(r) = "mac#eglMakeCurrent"
(* It draws in that surface from now on and no more in the one before; when the answer is 0 nothing changed. *)
fun egl_turn_to{p,c,e1,e2:agz}{w1,w2:addr}{n:int}(
    display_held: !EglDisplay(p, n), held: !EglContext(c, p), before: !EglSurface(
        e1,
        p,
        w1,
        true
    ) >> EglSurface(e1, p, w1, r == 0), surface: !EglSurface(e2, p, w2, false) >> EglSurface(
        e2,
        p,
        w2,
        r > 0
    ) | display: ptr(p),
    draw: ptr(e2),
    read: ptr(e2),
    context: ptr(c)
):<!wrt> #[r:nat] uint(r) = "mac#eglMakeCurrent"
(* It draws in none, whatever the answer: a context that is lost draws nothing either. *)
fun egl_end{p,e:agz}{w:addr}{n:int}(
    display_held: !EglDisplay(p, n), surface: !EglSurface(e, p, w, true) >> EglSurface(
        e,
        p,
        w,
        false
    ) | display: ptr(p),
    draw: ptr(null),
    read: ptr(null),
    context: ptr(null)
):<!wrt> EglDone = "mac#eglMakeCurrent"

(* The frame that was drawn goes to the screen; when the answer is 0 it did not. *)
fun eglSwapBuffers{p,e:agz}{w:addr}{n:int}(
    display_held: !EglDisplay(p, n), held: !EglSurface(e, p, w, true) | display: ptr(p),
    surface: ptr(e)
):<!wrt> EglDone = "mac#"
