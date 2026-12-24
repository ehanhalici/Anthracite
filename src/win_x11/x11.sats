%{#
#ifndef ANTH_X11_SATS
#define ANTH_X11_SATS

#include <poll.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <X11/keysym.h>

/* The first word a client message carries: its data is a union without a name, which ATS cannot say. */
static inline unsigned long anth_client_word(const XEvent *event) { return (unsigned long)event->xclient.data.l[0]; }

#endif
%}

(* Xlib and poll(2) as they answer: the .dats of this directory alone import this face, and read each
   answer once. A name of C is its own here; the second face of one function says what it is for.

   A Display is a ptr, a Window, an Atom, a KeySym and a Time a ulint. The int most calls answer says
   nothing: a request the server refuses is told later, to the handler of XSetErrorHandler. *)
staload "win_x11/win_state.sats"
staload "win_x11/x11_selection.sats"

macdef False = $extval(int, "False")
macdef True = $extval(int, "True")
(* No window, no atom, no pixmap: which of them, the place it stands in says. *)
macdef None = $extval(ulint, "None")
macdef CurrentTime = $extval(ulint, "CurrentTime")
macdef Success = $extval(int, "Success")

typedef XInt = [v:int] int(v)

(* ---- The connection ---- *)

(* name is the_null_ptr: the display of the environment. *)
fun XOpenDisplay(name: ptr):<!wrt> ptr = "mac#"
fun XCloseDisplay(dpy: ptr):<!wrt> int = "mac#"
fun XDefaultScreen(dpy: ptr):<!ref> int = "mac#"
fun XRootWindow(dpy: ptr, screen: int):<!ref> ulint = "mac#"
fun XConnectionNumber(dpy: ptr):<!ref> int = "mac#"
fun XFlush(dpy: ptr):<!wrt> int = "mac#"
fun XSync(dpy: ptr, discard: int):<!wrt> int = "mac#"

(* What the server refused: the error and the request, by their numbers in the protocol. *)
typedef XErrorEvent = $extype_struct "XErrorEvent" of {
    error_code = byte,
    request_code = byte
}

(* Told of every refused request, inside whichever Xlib call reads of it; the answer is not used. *)
fun x_error_told(dpy: ptr, error: &XErrorEvent):<1> int(0) = "ext#anth_x_error_told"
fun XSetErrorHandler(handler: (ptr, &XErrorEvent) -<fun1> int(0)):<!wrt> ptr = "mac#"

(* The atoms of the n names, in their order, in one question to the server. *)
fun XInternAtoms{n:nat}(
    dpy: ptr,
    names: &(@[string][n]),
    count: int(n),
    only_if_exists: int,
    atoms: &(@[ulint][n]) >> _
):<!wrt> int = "mac#"
fun XInternAtom(dpy: ptr, name: string, only_if_exists: int):<!wrt> ulint = "mac#"

(* ---- The window ---- *)

macdef AllocNone = $extval(int, "AllocNone")
macdef InputOutput = $extval(uint, "InputOutput")
macdef CWBackPixmap = $extval(ulint, "CWBackPixmap")
macdef CWEventMask = $extval(ulint, "CWEventMask")
macdef CWColormap = $extval(ulint, "CWColormap")
macdef ExposureMask = $extval(uint, "ExposureMask")
macdef KeyPressMask = $extval(uint, "KeyPressMask")
macdef KeyReleaseMask = $extval(uint, "KeyReleaseMask")
macdef ButtonPressMask = $extval(uint, "ButtonPressMask")
macdef ButtonReleaseMask = $extval(uint, "ButtonReleaseMask")
macdef PointerMotionMask = $extval(uint, "PointerMotionMask")
macdef StructureNotifyMask = $extval(uint, "StructureNotifyMask")
macdef FocusChangeMask = $extval(uint, "FocusChangeMask")
macdef PropertyChangeMask = $extval(uint, "PropertyChangeMask")

(* The attributes a window is made with here, those the three CW bits name. *)
typedef XSetWindowAttributes = $extype_struct "XSetWindowAttributes" of {
    background_pixmap = ulint,
    event_mask = lint,
    colormap = ulint
}

fun XCreateColormap(dpy: ptr, w: ulint, visual: ptr, alloc: int):<!wrt> ulint = "mac#"
fun XCreateWindow(
    dpy: ptr,
    parent: ulint,
    x: int,
    y: int,
    w: uint,
    h: uint,
    border: uint,
    depth: int,
    kind: uint,
    visual: ptr,
    named: ulint,
    attributes: &XSetWindowAttributes
):<!wrt> ulint = "mac#"
fun XDestroyWindow(dpy: ptr, w: ulint):<!wrt> int = "mac#"
fun XMapWindow(dpy: ptr, w: ulint):<!wrt> int = "mac#"
fun XStoreName(dpy: ptr, w: ulint, name: string):<!wrt> int = "mac#"
fun XSetWMProtocols(dpy: ptr, w: ulint, protocols: &ulint, count: int(1)):<!wrt> int = "mac#"

typedef XClassHint = $extype_struct "XClassHint" of {
    res_name = string,
    res_class = string
}

fun XSetClassHint(dpy: ptr, w: ulint, hint: &XClassHint):<!wrt> int = "mac#"

macdef PMinSize = $extval(lint, "PMinSize")

(* The fields flags names are read, and no other. *)
typedef XSizeHints = $extype_struct "XSizeHints" of {
    flags = lint,
    min_width = XInt,
    min_height = XInt
}

fun XSetWMNormalHints(dpy: ptr, w: ulint, hints: &XSizeHints):<!wrt> void = "mac#"

(* ---- The input method ---- *)

macdef XNInputStyle = $extval(string, "XNInputStyle")
macdef XNClientWindow = $extval(string, "XNClientWindow")
macdef XIMPreeditNothing = $extval(ulint, "XIMPreeditNothing")
macdef XIMStatusNothing = $extval(ulint, "XIMStatusNothing")

fun XSetLocaleModifiers(modifiers: string):<!wrt> ptr = "mac#"
(* The input method of the locale, or null: resources, name and kind are the_null_ptr. *)
fun XOpenIM(
    dpy: ptr,
    resources: ptr,
    name: ptr,
    kind: ptr
):<!wrt> [m:agez] (option_v(XimOpen(m), m > null) | ptr(m)) = "mac#"
fun XCloseIM{m:agz}(held: XimOpen(m) | im: ptr(m)):<!wrt> int = "mac#"
(* A context of im, or null, with two of its values given by name; last is the_null_ptr. *)
fun XCreateIC{m:agz}(
    held: !XimOpen(m) | im: ptr(m),
    style_name: string,
    style: ulint,
    window_name: string,
    window: ulint,
    last: ptr
):<!wrt> [c:agez] (option_v(XicOpen(c), c > null) | ptr(c)) = "mac#"
fun XDestroyIC{c:agz}(held: XicOpen(c) | ic: ptr(c)):<!wrt> void = "mac#"

(* ---- Events ---- *)

(* The numbers of the events, and of two buttons (X.h). *)
macdef KeyPress = $extval(int, "KeyPress")
macdef ButtonPress = $extval(int, "ButtonPress")
macdef ButtonRelease = $extval(int, "ButtonRelease")
macdef MotionNotify = $extval(int, "MotionNotify")
macdef Expose = $extval(int, "Expose")
macdef ConfigureNotify = $extval(int, "ConfigureNotify")
macdef SelectionClear = $extval(int, "SelectionClear")
macdef SelectionRequest = $extval(int, "SelectionRequest")
macdef SelectionNotify = $extval(Int, "SelectionNotify")
macdef ClientMessage = $extval(int, "ClientMessage")
macdef Button4 = $extval(uint, "Button4")
macdef Button5 = $extval(uint, "Button5")
(* The bits of the state word. *)
macdef ShiftMask = $extval(uint, "ShiftMask")
macdef ControlMask = $extval(uint, "ControlMask")
macdef Mod1Mask = $extval(uint, "Mod1Mask")

typedef XKeyEvent = $extype_struct "XKeyEvent" of {
    x = XInt,
    y = XInt,
    state = uint
}

typedef XButtonEvent = $extype_struct "XButtonEvent" of {
    x = XInt,
    y = XInt,
    state = uint,
    button = uint
}

typedef XMotionEvent = $extype_struct "XMotionEvent" of {
    x = XInt,
    y = XInt,
    state = uint
}

typedef XConfigureEvent = $extype_struct "XConfigureEvent" of {
    width = XInt,
    height = XInt
}

typedef XExposeEvent = $extype_struct "XExposeEvent" of {
    count = XInt
}

typedef XSelectionRequestEvent = $extype_struct "XSelectionRequestEvent" of {
    requestor = ulint,
    selection = ulint,
    target = ulint,
    property = ulint,
    time = ulint
}

typedef XSelectionEvent = $extype_struct "XSelectionEvent" of {
    type = XInt,
    serial = ulint,
    send_event = XInt,
    display = ptr,
    requestor = ulint,
    selection = ulint,
    target = ulint,
    property = ulint,
    time = ulint
}

(* An event is a union: type says which one of its other fields is there. *)
typedef XEvent = $extype_struct "XEvent" of {
    type = XInt,
    xkey = XKeyEvent,
    xbutton = XButtonEvent,
    xmotion = XMotionEvent,
    xconfigure = XConfigureEvent,
    xexpose = XExposeEvent,
    xselectionrequest = XSelectionRequestEvent,
    xselection = XSelectionEvent
}

(* An event that is only a SelectionNotify, to send. *)
typedef XSelectionTold = $extype_struct "XEvent" of {
    xselection = XSelectionEvent
}

(* The events that wait to be taken, those on their way read in. *)
fun XPending(dpy: ptr):<!wrt> int = "mac#"
(* Waits for an event when there is none. *)
fun XNextEvent(dpy: ptr, event: &XEvent? >> XEvent):<!wrt> int = "mac#"
(* Not 0 when the input method took the event for itself. *)
fun XFilterEvent(event: &XEvent, w: ulint):<!wrt> int = "mac#"
fun client_word(event: &XEvent):<> ulint = "mac#anth_client_word"

(* What a pressed key types, into the n bytes at text, and its symbol. The count answered is that of the
   bytes written; of a text longer than n nothing is written and the count is the room it asks for. What is
   not told (no symbol, say) is left as it was. *)
fun Xutf8LookupString{c:agz}{k:addr}{n:nat}(
    held: !XicOpen(c), at: !XKeyEvent @ k | ic: ptr(c),
    key: ptr(k),
    text: ptr,
    n: int(n),
    symbol: &ulint >> _,
    status: &int? >> int
):<!wrt> int = "mac#"
(* The same without an input method; compose is the_null_ptr. *)
fun XLookupString{n:nat}(
    key: &XKeyEvent,
    text: ptr,
    n: int(n),
    symbol: &ulint >> _,
    compose: ptr
):<!wrt> int = "mac#"
(* The symbol of the key itself, whatever is held with it: the one numbered index of its row. *)
fun XLookupKeysym(key: &XKeyEvent, index: int):<!wrt> ulint = "mac#"

(* The symbols of the keys that have a name in the program (keysymdef.h). *)
macdef XK_Left = $extval(int, "XK_Left")
macdef XK_KP_Left = $extval(int, "XK_KP_Left")
macdef XK_Right = $extval(int, "XK_Right")
macdef XK_KP_Right = $extval(int, "XK_KP_Right")
macdef XK_Up = $extval(int, "XK_Up")
macdef XK_KP_Up = $extval(int, "XK_KP_Up")
macdef XK_Down = $extval(int, "XK_Down")
macdef XK_KP_Down = $extval(int, "XK_KP_Down")
macdef XK_BackSpace = $extval(int, "XK_BackSpace")
macdef XK_Delete = $extval(int, "XK_Delete")
macdef XK_KP_Delete = $extval(int, "XK_KP_Delete")
macdef XK_Home = $extval(int, "XK_Home")
macdef XK_KP_Home = $extval(int, "XK_KP_Home")
macdef XK_End = $extval(int, "XK_End")
macdef XK_KP_End = $extval(int, "XK_KP_End")
macdef XK_Return = $extval(int, "XK_Return")
macdef XK_KP_Enter = $extval(int, "XK_KP_Enter")
macdef XK_Tab = $extval(int, "XK_Tab")
macdef XK_KP_Tab = $extval(int, "XK_KP_Tab")
macdef XK_ISO_Left_Tab = $extval(int, "XK_ISO_Left_Tab")
macdef XK_Escape = $extval(int, "XK_Escape")
macdef XK_Page_Up = $extval(int, "XK_Page_Up")
macdef XK_KP_Page_Up = $extval(int, "XK_KP_Page_Up")
macdef XK_Page_Down = $extval(int, "XK_Page_Down")
macdef XK_KP_Page_Down = $extval(int, "XK_KP_Page_Down")
macdef XK_F1 = $extval(int, "XK_F1")
macdef XK_F2 = $extval(int, "XK_F2")
macdef XK_F3 = $extval(int, "XK_F3")
macdef XK_F4 = $extval(int, "XK_F4")
macdef XK_F5 = $extval(int, "XK_F5")
macdef XK_F6 = $extval(int, "XK_F6")
macdef XK_F7 = $extval(int, "XK_F7")
macdef XK_F8 = $extval(int, "XK_F8")
macdef XK_F9 = $extval(int, "XK_F9")
macdef XK_F10 = $extval(int, "XK_F10")
macdef XK_F11 = $extval(int, "XK_F11")
macdef XK_F12 = $extval(int, "XK_F12")

(* ---- Selections ---- *)

(* The atoms every server has. *)
macdef XA_ATOM = $extval(ulint, "XA_ATOM")
macdef XA_INTEGER = $extval(ulint, "XA_INTEGER")
macdef XA_STRING = $extval(ulint, "XA_STRING")
macdef AnyPropertyType = $extval(ulint, "AnyPropertyType")
macdef PropModeReplace = $extval(int, "PropModeReplace")

fun XSetSelectionOwner(dpy: ptr, selection: ulint, owner: ulint, time: ulint):<!wrt> int = "mac#"
fun XGetSelectionOwner(dpy: ptr, selection: ulint):<!ref> ulint = "mac#"
fun XConvertSelection(
    dpy: ptr,
    selection: ulint,
    target: ulint,
    property: ulint,
    requestor: ulint,
    time: ulint
):<!wrt> int = "mac#"
fun XSendEvent(
    dpy: ptr,
    w: ulint,
    propagate: int,
    mask: lint,
    event: &XSelectionTold
):<!wrt> int = "mac#"

(* The property of w becomes the first m of the atoms, the one number, or the n bytes at data. *)
fun x_atoms_put{n,m:nat | m <= n}(
    dpy: ptr,
    w: ulint,
    property: ulint,
    kind: ulint,
    format: int(32),
    mode: int,
    atoms: &(@[ulint][n]),
    count: int(m)
):<!wrt> int = "mac#XChangeProperty"
fun x_number_put(
    dpy: ptr,
    w: ulint,
    property: ulint,
    kind: ulint,
    format: int(32),
    mode: int,
    number: &ulint,
    count: int(1)
):<!wrt> int = "mac#XChangeProperty"
fun x_bytes_put{n:nat}(
    dpy: ptr,
    w: ulint,
    property: ulint,
    kind: ulint,
    format: int(8),
    mode: int,
    data: ptr,
    count: int(n)
):<!wrt> int = "mac#XChangeProperty"

(* What a property held, in Xlib's own memory at l, which XFree ends, once: i items of f bits. *)
absview PropertyHeld(l:addr,f:int,i:int)

(* The property of w, whatever its type, from the word numbered start on and at most length words of four
   bytes; it is gone from the window when all of it was read and delete is True. Nothing is at data when
   there is no such property. *)
fun XGetWindowProperty(
    pf: !unit_v >> option_v(PropertyHeld(l, f, i), l > null) | dpy: ptr,
    w: ulint,
    property: ulint,
    start: lint,
    length: lint,
    delete: int,
    wanted: ulint,
    kind: &ulint >> _,
    format: &int >> int(f),
    items: &size_t >> size_t(i),
    rest: &ulint >> _,
    data: &ptr >> ptr(l)
):<!wrt> #[f:int; i:nat; l:agez] int = "mac#"
fun x_property_copy{l:agz}{f:int}{i,n:nat | PROPERTY_HOLDS(f,i,n)}(
    held: !PropertyHeld(l, f, i) | dst: ptr,
    data: ptr(l),
    n: size_t(n)
):<!wrt> ptr = "mac#memcpy"
fun x_property_free{l:agz}{f,i:int}(
    held: PropertyHeld(l, f, i) | data: ptr(l)
):<!wrt> int = "mac#XFree"

(* ---- Waiting ---- *)

macdef POLLIN = $extval(Int, "POLLIN")
macdef POLLERR = $extval(uint, "POLLERR")
macdef POLLHUP = $extval(uint, "POLLHUP")
macdef POLLNVAL = $extval(uint, "POLLNVAL")

typedef PollFd = $extype_struct "struct pollfd" of {
    fd = XInt,
    events = XInt,
    revents = XInt
}

(* Sleeps until one of the n has something to tell, at most ms milliseconds (below 0: as long as it takes):
   how many have, below 0 when a signal or an error broke it off. One with a negative fd is not asked. *)
fun os_poll{n:nat}(fds: &(@[PollFd][n]) >> _, n: ulint(n), ms: int):<!wrt> int = "mac#poll"
