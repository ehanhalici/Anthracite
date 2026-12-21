staload "ingress/ingress.sats"
staload "core_platform/platform.sats"

(* How long a wait may last: milliseconds, 0 not at all, ~1 until something happens. *)
typedef WaitMs = [m:int | m >= ~1] int(m)

(* plat_wait for at most ms: a failed poll is logged, and the caller's deadline or step budget
   bounds the retries. *)
fun platform_wait_logged(p: !Plat, ms: WaitMs):<1> void
(* Handles the pending events and drops them, at most left of them. *)
fun platform_drain{k:nat}(pf: !Ingress | left: int(k), p: !Plat):<1> void
