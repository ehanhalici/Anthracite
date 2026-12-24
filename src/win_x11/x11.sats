%{#
#ifndef ANTH_X11_SATS
#define ANTH_X11_SATS

#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <X11/keysym.h>

/* The first word a client message carries: its data is a union without a name, which ATS cannot say. */
static inline unsigned long anth_client_word(const XEvent *event) { return (unsigned long)event->xclient.data.l[0]; }

#endif
%}

(* Xlib as it answers: the .dats of this directory alone import this face, and read each
   answer once. A name of C is its own here; the second face of one function says what it is for.

   A Display is a ptr, a Window, an Atom, a KeySym and a Time a ulint. The int most calls answer says
   nothing: a request the server refuses is told later, to the handler of XSetErrorHandler. *)
staload "foundation/arith.sats"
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

(* ---- Images ---- *)

macdef TrueColor = $extval(int, "TrueColor")
macdef ZPixmap = $extval(Int, "ZPixmap")
macdef LSBFirst = $extval(Int, "LSBFirst")

(* How the server reads a pixel of the visual: the kind of visual, and the bits each colour has in it. *)
typedef Visual = $extype_struct "Visual" of {
    class = XInt,
    red_mask = ulint,
    green_mask = ulint,
    blue_mask = ulint
}

(* The visual is the connection's own: lent until it is given back, before the connection ends. *)
viewdef VisualLent(v:addr) = (Visual @ v, Visual @ v -<lin,prf> void)

(* What a window of the screen has when it is asked for nothing else: its visual, or null when the server
   names none; the bits of a pixel; and the graphics context that draws in it, the connection's own. *)
fun XDefaultVisual(
    dpy: ptr,
    screen: int
):<!ref> [v:agez] (option_v(VisualLent(v), v > null) | ptr(v)) = "mac#"
fun XDefaultDepth(dpy: ptr, screen: int):<!ref> int = "mac#"
fun XDefaultGC(dpy: ptr, screen: int):<!ref> ptr = "mac#"

(* Pixels in the program's memory, as Xlib is told of them. It asks for every field but its own
   functions, which XInitImage fills in. *)
typedef XImage = $extype_struct "XImage" of {
    width = XInt,
    height = XInt,
    xoffset = XInt,
    format = XInt,
    data = ptr,
    byte_order = XInt,
    bitmap_unit = XInt,
    bitmap_bit_order = XInt,
    bitmap_pad = XInt,
    depth = XInt,
    bytes_per_line = XInt,
    bits_per_pixel = XInt,
    red_mask = ulint,
    green_mask = ulint,
    blue_mask = ulint,
    obdata = ptr
}

(* 0 when the numbers of the image do not go together. *)
fun XInitImage(image: &XImage >> _):<!wrt> int = "mac#"
(* The k rows of the image from row y on, put in a window or a pixmap where they are in the image. Its data are
   the h rows of w pixels at l, with nothing between them; they are read before this returns, and Xlib
   counts their bytes in an int. *)
fun XPutImage{l:addr}{c,w,h,n:int | n <= c; 4 * n <= I32_MAX}{y,k:nat | y + k <= h}(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | dpy: ptr,
    into: ulint,
    gc: ptr,
    image: &XImage,
    from_x: int(0),
    from_y: int(y),
    to_x: int(0),
    to_y: int(y),
    width: uint(w),
    height: uint(k)
):<!wrt> int = "mac#"

(* A pixmap: a picture in the server's memory, by the name it is given here. It is freed by its name. *)
fun XCreatePixmap(dpy: ptr, like: ulint, w: uint, h: uint, depth: uint):<!wrt> ulint = "mac#"
fun XFreePixmap(dpy: ptr, pixmap: ulint):<!wrt> int = "mac#"
fun XCopyArea(
    dpy: ptr,
    from: ulint,
    into: ulint,
    gc: ptr,
    from_x: int,
    from_y: int,
    width: uint,
    height: uint,
    to_x: int,
    to_y: int
):<!wrt> int = "mac#"
(* Whether the server tells of what a copy could not show, or that it could show everything. *)
fun XSetGraphicsExposures(dpy: ptr, gc: ptr, told: int):<!wrt> int = "mac#"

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
(* The symbol of a pressed key with what is held, without an input method; compose is the_null_ptr. The bytes
   written are not UTF-8 but those of the locale. *)
fun XLookupString{n:nat}(
    key: &XKeyEvent,
    text: ptr,
    n: int(n),
    symbol: &ulint >> _,
    compose: ptr
):<!wrt> int = "mac#"
(* The symbol of the key itself, whatever is held with it: the one numbered index of its row. *)
fun XLookupKeysym(key: &XKeyEvent, index: int):<!wrt> ulint = "mac#"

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
