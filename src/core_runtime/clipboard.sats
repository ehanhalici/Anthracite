staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"

(* 1 when the text came back through our own CLIPBOARD selection, else 0 (the outcome is logged). *)
fun clipboard_selftest(pf: !Ingress | p: !Plat):<1> [r:nat | r <= 1] int(r)
