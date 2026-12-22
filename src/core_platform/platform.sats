staload "flag.sats"
staload "foundation/pixel.sats"

absviewtype Plat = ptr

fun plat_open():<1> Plat
fun plat_close(p: Plat):<!wrt> void
fun plat_ok(p: !Plat):<> bool
(* The window size: positive and at most PX_MAX (an X11 resize enters only through
   ingress_next_event, whose resize gate rejects a size outside 1..PX_MAX). The window opens at
   the default size. *)
#define PLAT_DEFAULT_W 1100
#define PLAT_DEFAULT_H 720
fun platform_dimensions(p: !Plat):<> @(PxPos, PxPos)
fun plat_set_wh(p: !Plat, w: PxPos, h: PxPos):<!wrt> void
fun plat_running(p: !Plat):<!ref> Toggle
fun plat_stop(p: !Plat):<!wrt> void

(* How long a wait may last: milliseconds, 0 not at all, ~1 until something happens. *)
typedef WaitMs = [m:int | m >= ~1] int(m)

(* From now on a wait (ingress_wait, src/ingress/ingress.sats) also wakes when fd has something to
   read (the file change notifications); ~1 is no descriptor and changes nothing. *)
fun plat_also_wake(p: !Plat, fd: [d:int | d >= ~1] int(d)):<1> void
(* The raw event reads (plat_next, plat_reply, plat_read) and the wait for events (plat_wait,
   plat_pending) are in core_platform/x11_events.sats, a raw face: only src/ingress decodes events
   and waits for them, under the Ingress capability (tools/lint/ats_modules.py M005). *)
fun plat_ensure_im(p: !Plat):<!wrt> void
fun plat_swap(p: !Plat):<!wrt> void

(* Which X selection: CLIPBOARD (copy and paste) or PRIMARY (the last selected text). *)
datatype Selection =
    | SelClipboard of ()
    | SelPrimary of ()

fun plat_own(p: !Plat, sel: Selection):<!wrt> void
fun plat_paste(p: !Plat, sel: Selection):<!wrt> void
(* The X server reports this window as the selection owner (after plat_own). *)
fun plat_owns(p: !Plat, sel: Selection):<!ref> bool
