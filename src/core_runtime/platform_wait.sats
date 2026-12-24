staload "ingress/ingress.sats"
staload "win/win.sats"
staload "foundation/instant.sats"

(* ingress_wait for at most ms: a failed poll is logged, and the caller's deadline or step budget
   bounds the retries. *)
fun platform_wait_logged(pf: !Ingress | p: !Plat, ms: WaitMs):<1> void
(* Handles the pending events and drops them, at most left of them. *)
fun platform_drain{k:nat}(pf: !Ingress | left: int(k), p: !Plat):<1> void
