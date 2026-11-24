staload "flag.sats"
staload "core_platform/x11.sats"

absviewtype Plat = ptr

fun plat_open(): Plat
fun plat_close(p: Plat): void
fun plat_ok(p: !Plat): bool
(* The window size: positive (an X11 resize enters only through ingress_next_event,
   which rejects a zero or negative size). The window opens at the default size. *)
#define PLAT_DEFAULT_W 1100
#define PLAT_DEFAULT_H 720
fun platform_dimensions(p: !Plat, w: &int? >> int(w), h: &int? >> int(h)): #[w,h:pos] void
fun plat_set_wh{w,h:pos}(p: !Plat, w: int(w), h: int(h)): void
fun plat_running(p: !Plat): Toggle
fun plat_stop(p: !Plat): void
(* Events queued and ready to read; 0 when a termination signal was received. *)
fun plat_pending(p: !Plat): [n:nat] int(n)
(* Events ready (>= 0), or ~1 when the poll failed (the caller logs it). *)
fun plat_wait(p: !Plat, ms: int): [r:int | r >= ~1] int(r)
fun plat_next(p: !Plat, ev: &event? >> event): void
fun plat_ensure_im(p: !Plat): void
fun plat_swap(p: !Plat): void
fun plat_own(p: !Plat, primary: bool): void
fun plat_paste(p: !Plat, primary: bool): void
(* The X server reports this window as the selection owner (after plat_own). *)
fun plat_owns(p: !Plat, primary: bool): bool
fun plat_reply(p: !Plat, ev: &event, data: ptr, n: int): void
(* The bytes of the selection property copied into dst: at most cap, 0 when none. *)
fun plat_read{c:nat}(p: !Plat, ev: &event, dst: ptr, cap: int(c)): [n:nat | n <= c] int(n)
