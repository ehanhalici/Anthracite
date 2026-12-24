%{#
#ifndef ANTH_GLX_SATS
#define ANTH_GLX_SATS

#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <GL/glx.h>

/* create is what glXGetProcAddressARB answered: only C calls a function through a pointer. */
static inline GLXContext anth_glx_create(void *create, Display *dpy, GLXFBConfig config, GLXContext share, Bool direct, const int *attributes) { return ((PFNGLXCREATECONTEXTATTRIBSARBPROC)create)(dpy, config, share, direct, attributes); }

#endif
%}

(* The GLX calls, and the one Xlib call that frees what they list: surf_gl_x11.dats alone imports this
   face. *)
staload "surf_gl_x11/surf_state.sats"

macdef True = $extval(int, "True")
(* What ends an attribute list. *)
macdef None = $extval(int, "None")
macdef NO_WINDOW = $extval(ulint, "None")

macdef GLX_X_RENDERABLE = $extval(int, "GLX_X_RENDERABLE")
macdef GLX_DRAWABLE_TYPE = $extval(int, "GLX_DRAWABLE_TYPE")
macdef GLX_WINDOW_BIT = $extval(int, "GLX_WINDOW_BIT")
macdef GLX_RENDER_TYPE = $extval(int, "GLX_RENDER_TYPE")
macdef GLX_RGBA_BIT = $extval(int, "GLX_RGBA_BIT")
macdef GLX_X_VISUAL_TYPE = $extval(int, "GLX_X_VISUAL_TYPE")
macdef GLX_TRUE_COLOR = $extval(int, "GLX_TRUE_COLOR")
macdef GLX_RED_SIZE = $extval(int, "GLX_RED_SIZE")
macdef GLX_GREEN_SIZE = $extval(int, "GLX_GREEN_SIZE")
macdef GLX_BLUE_SIZE = $extval(int, "GLX_BLUE_SIZE")
macdef GLX_ALPHA_SIZE = $extval(int, "GLX_ALPHA_SIZE")
macdef GLX_DEPTH_SIZE = $extval(int, "GLX_DEPTH_SIZE")
macdef GLX_DOUBLEBUFFER = $extval(int, "GLX_DOUBLEBUFFER")
macdef GLX_CONTEXT_MAJOR_VERSION = $extval(int, "GLX_CONTEXT_MAJOR_VERSION_ARB")
macdef GLX_CONTEXT_MINOR_VERSION = $extval(int, "GLX_CONTEXT_MINOR_VERSION_ARB")
macdef GLX_CONTEXT_PROFILE_MASK = $extval(int, "GLX_CONTEXT_PROFILE_MASK_ARB")
macdef GLX_CONTEXT_CORE_PROFILE_BIT = $extval(int, "GLX_CONTEXT_CORE_PROFILE_BIT_ARB")

(* The configurations of screen that have what is asked, the best first, for XFree to free: the first one
   is there when the list is and count is above 0. attributes holds k pairs of a name and its value, and
   None after them. *)
fun glXChooseFBConfig{k:nat}(
    dpy: ptr,
    screen: int,
    attributes: &(@[int][2 * k + 1]),
    count: &int? >> int(n)
):<!wrt> #[l:agez; n:int] (option_v(ptr @ l, l > null && n > 0) | ptr(l)) = "mac#"

(* The fields of XVisualInfo that are read. *)
typedef VisualInfo = $extype_struct "XVisualInfo" of {
    visual = ptr,
    depth = [d:int] int(d)
}

(* What windows of the configuration are made with, for XFree to free, or null. *)
fun glXGetVisualFromFBConfig(
    dpy: ptr,
    config: ptr
):<!wrt> [l:agez] (option_v(VisualInfo @ l, l > null) | ptr(l)) = "mac#"

(* The list at p, whose first element the caller gives back. *)
fun glx_list_free{a:t@ype}{l:agz}(held: a @ l | p: ptr(l)):<!wrt> int = "mac#XFree"

(* The function of that name, or null when the library has none. *)
fun glXGetProcAddressARB(name: string):<!wrt> Ptr0 = "mac#"
(* Calls the glXCreateContextAttribsARB at create. *)
fun glx_context_create{f:agz}{k:nat}(
    create: ptr(f),
    dpy: ptr,
    config: ptr,
    share: ptr,
    direct: int,
    attributes: &(@[int][2 * k + 1])
):<!wrt> [l:agez] (option_v(GlxContext(l), l > null) | ptr(l)) = "mac#anth_glx_create"
fun glXDestroyContext{l:agz}(held: GlxContext(l) | dpy: ptr, context: ptr(l)):<!wrt> void = "mac#"
(* 0 when the context could not be made the current one. *)
fun glXMakeCurrent{l:agz}(
    held: !GlxContext(l) | dpy: ptr,
    window: ulint,
    context: ptr(l)
):<!wrt> int = "mac#"
(* No context is current from now on: window is NO_WINDOW, none the_null_ptr. *)
fun glx_let_go(dpy: ptr, window: ulint, none: ptr):<!wrt> int = "mac#glXMakeCurrent"
fun glXSwapBuffers(dpy: ptr, window: ulint):<!wrt> void = "mac#"
