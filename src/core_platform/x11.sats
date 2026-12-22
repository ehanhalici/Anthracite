%{#
#include "core_platform/x11.cats"
%}

staload "core_platform/input.sats"

abst@ype event = $extype "anth_event"

macdef EV_CLOSE = $extval(int, "ANTH_EV_CLOSE")
macdef EV_RESIZE = $extval(int, "ANTH_EV_RESIZE")
macdef EV_EXPOSE = $extval(int, "ANTH_EV_EXPOSE")
macdef EV_KEY = $extval(int, "ANTH_EV_KEY")
macdef EV_DOWN = $extval(int, "ANTH_EV_DOWN")
macdef EV_UP = $extval(int, "ANTH_EV_UP")
macdef EV_MOTION = $extval(int, "ANTH_EV_MOTION")
macdef EV_WHEEL = $extval(int, "ANTH_EV_WHEEL")
macdef EV_SEL_REQ = $extval(int, "ANTH_EV_SEL_REQ")
macdef EV_SEL_NOTIFY = $extval(int, "ANTH_EV_SEL_NOTIFY")
macdef EV_SEL_CLEAR = $extval(int, "ANTH_EV_SEL_CLEAR")

(* What the C event is: its kind word (anth_event.kind), read here only, as a value. *)
fun event_of(ev: &event):<> EvKind

fun ev_kind(ev: &event):<> int = "mac#anth_ev_kind"

fun x_err_install():<!wrt> void = "mac#anth_xerr_install"
fun x_open(name: ptr):<!wrt> ptr = "mac#XOpenDisplay"
fun x_default_screen(dpy: ptr):<!ref> int = "mac#XDefaultScreen"
fun x_root(dpy: ptr, screen: int):<!ref> ulint = "mac#XRootWindow"
fun x_create_colormap(dpy: ptr, w: ulint, vis: ptr, alloc: int):<!wrt> ulint = "mac#XCreateColormap"
(* Xlib status results are returned (the C face has them); the calls whose status carries no
   outcome are consumed by x_done in platform.dats. *)
fun x_store_name(dpy: ptr, w: ulint, name: string):<!wrt> int = "mac#XStoreName"
fun x_intern(dpy: ptr, name: string, only: int):<!wrt> ulint = "mac#XInternAtom"
fun x_map(dpy: ptr, w: ulint):<!wrt> int = "mac#XMapWindow"
fun x_flush(dpy: ptr):<!wrt> int = "mac#XFlush"
fun x_sync(dpy: ptr, discard: int):<!wrt> int = "mac#XSync"
fun x_pending(dpy: ptr):<!wrt> int = "mac#XPending"
fun x_destroy(dpy: ptr, w: ulint):<!wrt> int = "mac#XDestroyWindow"
fun x_close(dpy: ptr):<!wrt> int = "mac#XCloseDisplay"
fun x_free(p: ptr):<!wrt> int = "mac#XFree"
fun x_alloc_none():<> int = "mac#anth_alloc_none"

fun x_choose_fb(
    dpy: ptr,
    screen: int,
    fb: &ptr >> _,
    visual: &ptr >> _,
    vi: &ptr >> _,
    list: &ptr >> _,
    depth: &int >> _
):<!wrt> int = "mac#anth_choose_fb"
fun x_ulint0():<> ulint = "mac#anth_ulint0"
fun x_create_window(
    dpy: ptr,
    root: ulint,
    vis: ptr,
    depth: int,
    x: int,
    y: int,
    w: int,
    h: int,
    cmap: ulint
):<!wrt> ulint = "mac#anth_create_window"
fun x_wm(dpy: ptr, win: ulint, atom: ulint):<!wrt> void = "mac#anth_wm"
fun x_create_ctx(dpy: ptr, fb: ptr):<!wrt> ptr = "mac#anth_create_ctx"
fun x_make_current(dpy: ptr, win: ulint, ctx: ptr):<!wrt> int = "mac#anth_make_current"
fun x_make_current_drop(dpy: ptr, win: ulint, ctx: ptr):<!wrt> int = "mac#anth_make_current"
fun x_swap(dpy: ptr, win: ulint):<!wrt> void = "mac#anth_swap"
fun x_destroy_ctx(dpy: ptr, ctx: ptr):<!wrt> void = "mac#anth_destroy_ctx"
fun x_open_im(dpy: ptr, win: ulint, im: &ptr >> _, ic: &ptr >> _):<!wrt> void = "mac#anth_open_im"
fun x_close_im(im: ptr, ic: ptr):<!wrt> void = "mac#anth_close_im"
fun x_fd(dpy: ptr):<!ref> int = "mac#anth_x_fd"
fun x_poll(fd: int, ms: int):<!ref> int = "mac#anth_poll"
(* The event loop sleeps on the X connection and on the file change notifications at once:
   both are put in one epoll set, whose own descriptor is then polled. The record passed to
   epoll_ctl is built in ATS (platform.dats). *)
fun os_epoll_create(flags: int):<!wrt> int = "mac#epoll_create1"
fun os_epoll_ctl(epfd: int, how: int, fd: int, record: ptr):<!wrt> int = "mac#epoll_ctl"
fun x_next(dpy: ptr, ic: ptr, wm: ulint, ev: &event? >> event):<!wrt> void = "mac#anth_next"

fun ev_x(ev: &event):<> int = "mac#anth_ev_x"
fun ev_y(ev: &event):<> int = "mac#anth_ev_y"
fun ev_w(ev: &event):<> int = "mac#anth_ev_w"
fun ev_h(ev: &event):<> int = "mac#anth_ev_h"
fun ev_button(ev: &event):<> int = "mac#anth_ev_button"
fun ev_mods(ev: &event):<> int = "mac#anth_ev_mods"
fun ev_atom2(ev: &event):<> ulint = "mac#anth_ev_atom2"
fun ev_text(ev: &event, dst: ptr, n: int):<!wrt> int = "mac#anth_ev_text"
fun ev_key_char(ev: &event):<> int = "mac#anth_ev_key_char"
fun ev_keysym(ev: &event):<> int = "mac#anth_ev_keysym"

fun mod_ctrl():<> int = "mac#anth_mod_ctrl"
fun mod_shift():<> int = "mac#anth_mod_shift"
fun mod_alt():<> int = "mac#anth_mod_alt"

fun x_install_signals():<!wrt> void = "mac#anth_install_signals"
fun x_sig_exit():<!ref> int = "mac#anth_sig_received"

fun x_sel_reply(
    dpy: ptr,
    ev: &event,
    data: ptr,
    n: int,
    utf8: ulint,
    targets: ulint,
    png: ulint
):<!wrt> void = "mac#anth_sel_reply"
fun x_sel_read(
    dpy: ptr,
    win: ulint,
    prop: ulint,
    dst: ptr,
    cap: int
):<!wrt> int = "mac#anth_sel_read"
fun x_sel_convert(
    dpy: ptr,
    win: ulint,
    sel: ulint,
    target: ulint,
    prop: ulint
):<!wrt> void = "mac#anth_sel_convert"
fun x_sel_own(dpy: ptr, sel: ulint, win: ulint):<!wrt> void = "mac#anth_sel_own"
fun x_sel_owner(dpy: ptr, sel: ulint):<!ref> ulint = "mac#anth_sel_owner"
