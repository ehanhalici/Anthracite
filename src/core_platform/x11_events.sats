staload "mem.sats"
staload "core_platform/x11.sats"
staload "core_platform/platform.sats"

(* The raw X11 event reads of a Plat. A raw outside-world face (tools/lint/ats_modules.py
   RAW_FACES, M005): only src/ingress imports it, where ingress_next_event decodes each event
   once into a typed Event; the rest of the program never sees a raw event. Implemented in
   core_platform/platform.dats. *)
fun plat_next(p: !Plat, ev: &event? >> event):<!wrt> void
(* Events queued and ready to read; 0 when a termination signal was received. *)
fun plat_pending(p: !Plat):<1> [n:nat] int(n)
(* Events ready (>= 0), or ~1 when the poll failed (the caller logs it). *)
fun plat_wait(p: !Plat, ms: WaitMs):<1> [r:int | r >= ~1] int(r)
(* Answers a selection request with the whole contents of data. *)
fun plat_reply(p: !Plat, ev: &event, data: !Buf):<!wrt> void
(* The bytes of the selection property copied into dst: at most cap, 0 when none. *)
fun plat_read{c:nat}(p: !Plat, ev: &event, dst: ptr, cap: int(c)):<1> [n:nat | n <= c] int(n)
