#ifndef ANTHRACITE_X11_STATUS_HATS
#define ANTHRACITE_X11_STATUS_HATS

(* The int status of an Xlib call that has no outcome to act on (XDestroyWindow, XFree, XFlush,
   XCloseDisplay and the like answer success; a failed request arrives through the error handler,
   x_error_told): consumed here, by name. *)
fn x_done{v:int}(
    status: int(v)
):<> void = (* no outcome in the status: errors arrive by the handler *) seen_int(status)

#endif
