%{#
#include "surf_gl_x11/glx.cats"
%}

(* The GLX calls and the one Xlib call that frees what they list. *)
fun x_choose_fb(
    dpy: ptr,
    screen: int,
    fb: &ptr >> _,
    visual: &ptr >> _,
    vi: &ptr >> _,
    list: &ptr >> _,
    depth: &int >> _
):<!wrt> int = "mac#anth_choose_fb"
fun x_create_ctx(dpy: ptr, fb: ptr):<!wrt> ptr = "mac#anth_create_ctx"
fun x_make_current(dpy: ptr, win: ulint, ctx: ptr):<!wrt> int = "mac#anth_make_current"
fun x_swap(dpy: ptr, win: ulint):<!wrt> void = "mac#anth_swap"
fun x_destroy_ctx(dpy: ptr, ctx: ptr):<!wrt> void = "mac#anth_destroy_ctx"
fun glx_list_free(p: ptr):<!wrt> int = "mac#XFree"
