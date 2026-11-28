staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"

absviewtype App = ptr

fun app_open(pf: !Ingress | vault: string): App
fun app_free(pf: !Ingress | a: App): void
(* The frame's time and its work budgets' clock are read through ingress (pf). *)
fun app_draw(pf: !Ingress | a: !App, f: !Font, r: !Rend, w: int, h: int): void
fun app_work_pending(pf: !Ingress | a: !App): bool
(* Milliseconds the loop may sleep: 0 when a repaint is due, ~1 when no deadline is armed (wait for input). *)
fun app_idle_wait(pf: !Ingress | a: !App): [r:int | r >= ~1] int(r)
(* One typed event from ingress_next_event (consumed); w and h are the window size before it. *)
fun app_event(pf: !Ingress | a: !App, p: !Plat, f: !Font, r: !Rend, ev: Event, w: int, h: int): void
(* A motion that changes what is drawn (hover zones, drags); false for any other event. *)
fun app_motion_changes(a: !App, ev: !Event): bool
(* 1 when every application selftest passed, 0 otherwise. *)
(* The changes other programs made since the last call (watched with inotify): the tree is
   listed again, clean tabs are read again and conflicting ones ask for the merge. true
   when there were any. *)
fun app_external_poll(pf: !Ingress | a: !App): bool
(* The descriptor that becomes readable when there are changes (~1 none). *)
fun app_watch_fd(a: !App): [r:int | r >= ~1] int(r)
(* The settings' frame trace switch (ANTHRACITE_TRACE_FRAMES overrides it). *)
fun app_trace_frames(a: !App): bool
fun app_selftest(pf: !Ingress | r: !Rend, fixture_root: string): [r:nat | r <= 1] int(r)
